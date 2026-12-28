#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   guochenyang
#@Contact   	:   377012421@qq.com
#@Date          :   2020-07-02 11:00:43
#@License   	:   Mulan PSL v2
#@Desc          :   verification ipvsadm‘s DR_rr model
#####################################
source "${OET_PATH}"/libs/locallibs/common_lib.sh

# 本文件所在目录（.../ipvsadm/common），用于把 RS 侧脚本下发给 node2/node3。
# 不能用 ./../common：它取决于调用者的 cwd，pre_test 与 run_test 的 cwd 一旦不同
# 就会得到 "No such file or directory"。
IPVS_COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

function RANDOM_IP() {
    while true; do
        if [ "$(systemd-detect-virt)" = "qemu" ]; then
            NODENIC="${NODE1_NIC}"
        else
            NODENIC="$(TEST_NIC 1)"
        fi
        random_ip=$(ip -4 -o addr show dev "$NODENIC" | head -n 1 | awk '{print $4}' | cut -d/ -f1 | cut -d. -f1-3).$(shuf -e $(seq 50 254) | head -n 1)
        ping -c 3 "${random_ip}" &>/dev/null || {
            printf "%s" "$random_ip"
            break
        }
    done
}

# RANDOM_IP 只保证地址当前空闲，不保证互不相同；后端地址重复会让
# `ipvsadm -a` 报 "Destination already exists"，实际只挂上一个后端而断言仍按两个算。
function pick_unique_ip() {
    local candidate attempt
    for attempt in $(seq 1 10); do
        candidate=$(RANDOM_IP)
        [ -z "${candidate}" ] && continue
        case " ${IPVS_USED_IPS} " in
        *" ${candidate} "*)
            LOG_WARN "random IP ${candidate} is already used, retrying"
            continue
            ;;
        esac
        IPVS_USED_IPS="${IPVS_USED_IPS} ${candidate}"
        printf "%s" "${candidate}"
        return 0
    done
    LOG_ERROR "could not pick a unique random IP after 10 attempts (already used:${IPVS_USED_IPS})"
    return 1
}

# 多机用例的必备前提：远端节点在用例动手前必须可达。
# 227 的 8 个 TUN 用例全部失败在 `Failed to connect the remote machine:10.0.0.20`
# （10.0.0.20 是框架按 NODE2_IPV4 下发的 node2 地址，不是脚本里的常量），
# 之后 grep 变成 `No such file or directory`、CHECK_RESULT 拿到空串，
# 真实原因被断言噪声埋掉。这里在动手前把"节点不可达"判红并打印现场。
# 探测走 P_SSH_CMD（paramiko 密码认证，和用例后面用的是同一条链路）；
# 不用 `ssh -o BatchMode=yes`，因为 BatchMode 禁用密码认证，本环境没有免密
# 密钥，那样只会把"没有密钥"误判成"节点不可达"。
function assert_node_reachable() {
    local node=$1 addr
    eval "addr=\${NODE${node}_IPV4-}"
    if [ -z "${addr}" ]; then
        LOG_ERROR "node ${node} has no NODE${node}_IPV4; suite json machine num does not cover this node"
        LOG_ERROR "ip -o addr show:$(printf '\n%s' "$(ip -o addr show 2>&1)")"
        LOG_ERROR "ip route show:$(printf '\n%s' "$(ip route show 2>&1)")"
        CHECK_RESULT 1 0 0 "node ${node} address missing; suite json machine num is too small for this case"
        exit 1
    fi
    if ! ping -c 1 -W 2 "${addr}" >/dev/null 2>&1; then
        LOG_WARN "node ${node} (${addr}) does not answer ping; probing ssh anyway (ICMP may be filtered)"
    fi
    if ! P_SSH_CMD --node "${node}" --cmd "true"; then
        LOG_ERROR "node ${node} (${addr}) is not reachable before the case starts"
        LOG_ERROR "ip -o addr show:$(printf '\n%s' "$(ip -o addr show 2>&1)")"
        LOG_ERROR "ip route show:$(printf '\n%s' "$(ip route show 2>&1)")"
        CHECK_RESULT 1 0 0 "node ${node} (${addr}) is not reachable before the case starts"
        exit 1
    fi
    LOG_INFO "node ${node} (${addr}) is reachable"
}

# TUN 模式的 director 必须把 VIP 绑成 /32：
# 本套 VIP 由 RANDOM_IP 从 node1 管理网卡所在网段里取（10.0.0.x），
# 写成 VIP/24 dev tunl0 会给管理网段再插一条 connected 路由，
# 227 实测管理网卡的 SSH 立刻全部超时（16:33:33 加地址，16:34:18 起
# node2/3/4 全部 `Failed to connect`，post_test 删掉该地址后立即恢复）。
# /32 只加一条主机路由，不动 10.0.0.0/24 走 eth0 的既有路由。
function add_vip_on_tunl0() {
    local node
    ip addr add "${ipvs_vip}"/32 dev tunl0 || {
        LOG_ERROR "failed to add VIP ${ipvs_vip}/32 on tunl0"
        return 1
    }
    # /32 是本机地址，内核 local 表会把它解析成 `local ... dev lo`，与地址挂在
    # 哪个设备无关；用 `ip route get` 要求 dev tunl0 是伪命题（247 八例全红在
    # 这一步）。改为直接查地址表，同时保留下面"管理网段路由不能走 tunl0"的反证。
    if ! ip -4 -o addr show dev tunl0 | tr ' ' '\n' | grep -qxF "${ipvs_vip}/32"; then
        LOG_ERROR "VIP ${ipvs_vip}/32 is not assigned to tunl0: $(ip -4 -o addr show dev tunl0 2>&1)"
        return 1
    fi
    # 反证：管理网段的路由必须仍然走管理网卡，不能被 tunl0 抢走。
    for node in 2 3 4; do
        eval "local addr=\${NODE${node}_IPV4-}"
        [ -z "${addr}" ] && continue
        if ip route get "${addr}" | grep -q "dev tunl0"; then
            LOG_ERROR "management route to node${node} (${addr}) now goes through tunl0: $(ip route get "${addr}" 2>&1)"
            LOG_ERROR "ip route show:$(printf '\n%s' "$(ip route show 2>&1)")"
            return 1
        fi
    done
    return 0
}

# 从 node4 取回 curl 结果。SFTP 失败或文件不存在都判红：
# 227 里 SFTP 因节点超时失败后，`grep ./result_curl.txt` 只把
# `No such file or directory` 打到 stderr，CHECK_RESULT 拿到空串，
# 失败原因被记成"断言不符"。
function fetch_curl_result() {
    local remote=$1 local_file=$2 node=${3-4}
    rm -f "${local_file}"
    if ! SFTP get --localdir ./ --remotefile "${remote}" --remotedir /tmp --node "${node}"; then
        LOG_ERROR "SFTP get ${remote} from node ${node} failed"
        P_SSH_CMD --node "${node}" --cmd "ls -l /tmp/${remote} /tmp/result_curl.* 2>&1; cat /tmp/result_curl.stderr 2>&1"
        CHECK_RESULT 1 0 0 "SFTP get ${remote} from node ${node} failed"
        exit 1
    fi
    # 只判"文件不存在"：文件存在但 0 行是合法状态（on_firewalld 把 VIP 全阻断时
    # 6 次 curl 全部失败，结果文件就是空的），不能把它当成取文件失败。
    if [ ! -f "${local_file}" ]; then
        LOG_ERROR "${local_file} does not exist after fetching ${remote} from node ${node}"
        ls -l "${local_file}" 2>&1
        P_SSH_CMD --node "${node}" --cmd "ls -l /tmp/${remote} 2>&1; cat /tmp/result_curl.stderr 2>&1"
        CHECK_RESULT 1 0 0 "${local_file} does not exist after fetching ${remote} from node ${node}"
        exit 1
    fi
    LOG_INFO "fetched ${remote} from node ${node} ($(wc -l <"${local_file}") lines)"
}

# 把 RS 侧脚本先落盘到节点 /tmp，并在失败时打印本地与两个节点的 ls -l。
# 用 IPVS_COMMON_DIR 而不是 ./../common；pre_test 就调用它，避免 run_test 才拷贝
# 时 SFTP 失败被后续 grep/curl 噪声盖住（247 的 8 个 TUN 用例就是这样只剩
# "bash: /tmp/LVS_TUN_RIP_config.sh: No such file or directory"）。
function rs_config_stage() {
    local script=$1
    shift
    local nodes="$*" node out rc
    if [ ! -f "${IPVS_COMMON_DIR}/${script}" ]; then
        LOG_ERROR "local ${IPVS_COMMON_DIR}/${script} is missing"
        ls -l "${IPVS_COMMON_DIR}/${script}" 2>&1
        P_SSH_CMD --node 2 --cmd "ls -l /tmp/${script} 2>&1"
        P_SSH_CMD --node 3 --cmd "ls -l /tmp/${script} 2>&1"
        rc=1
        CHECK_RESULT "${rc}" 0 0 "local ${script} missing under ${IPVS_COMMON_DIR}"
        exit 1
    fi
    for node in ${nodes}; do
        if ! SFTP put --localdir "${IPVS_COMMON_DIR}" --localfile "${script}" --remotedir /tmp --node "${node}"; then
            LOG_ERROR "SFTP put ${script} to node ${node} failed"
            ls -l "${IPVS_COMMON_DIR}/${script}" 2>&1
            P_SSH_CMD --node 2 --cmd "ls -l /tmp/${script} 2>&1"
            P_SSH_CMD --node 3 --cmd "ls -l /tmp/${script} 2>&1"
            rc=1
            CHECK_RESULT "${rc}" 0 0 "SFTP put ${script} to node ${node} failed"
            exit 1
        fi
        out=$(P_SSH_CMD --node "${node}" --cmd "ls -l /tmp/${script}" 2>&1)
        rc=$?
        if [ "${rc}" -ne 0 ]; then
            LOG_ERROR "node ${node}: /tmp/${script} is missing after SFTP put (rc=${rc})"
            ls -l "${IPVS_COMMON_DIR}/${script}" 2>&1
            P_SSH_CMD --node 2 --cmd "ls -l /tmp/${script} 2>&1"
            P_SSH_CMD --node 3 --cmd "ls -l /tmp/${script} 2>&1"
            CHECK_RESULT "${rc}" 0 0 "node ${node}: /tmp/${script} missing after SFTP put"
            exit 1
        fi
        LOG_INFO "node ${node}: $(printf '%s' "$out" | tail -n 1)"
    done
    return 0
}

# 下发并执行 RS 侧配置脚本（LVS_DR_RIP_config.sh / LVS_TUN_RIP_config.sh）。
# 227 的 8 个 TUN 用例里 SFTP/P_SSH_CMD 的返回码全被丢掉：node2/3/4 全部超时后，
# 现场只剩一条 `grep: ./result_curl.txt: No such file or directory`。
function rs_config_start() {
    local script=$1 node=$2 rs_ip=$3 nic
    eval "nic=\${NODE${node}_NIC-}"
    rs_config_stage "${script}" "${node}"
    if ! P_SSH_CMD --node "${node}" --cmd "
    sed -i 's/ipvs_vip/${ipvs_vip}/g' /tmp/${script};
    sed -i 's/ipvs_eth/${nic}/g' /tmp/${script};
    sed -i 's/serveripvs_ip/${rs_ip}/g' /tmp/${script};
    bash -x /tmp/${script} start;"; then
        LOG_ERROR "node ${node}: ${script} start failed"
        ls -l "${IPVS_COMMON_DIR}/${script}" 2>&1
        P_SSH_CMD --node 2 --cmd "ls -l /tmp/${script} 2>&1"
        P_SSH_CMD --node 3 --cmd "ls -l /tmp/${script} 2>&1"
        CHECK_RESULT 1 0 0 "node ${node}: ${script} start failed"
        exit 1
    fi
    LOG_INFO "node ${node}: ${script} started (VIP ${ipvs_vip}, RS ${rs_ip})"
}

# node4 上连打 6 次 VIP 并取回结果。save_as 不是 result_curl.txt 时
# 远端先 mv 成该名字（on_firewalld/off_httpd 的 result_curl1.txt 用法）。
function curl_vip_6() {
    local save_as=${1-result_curl.txt} remote_cmd
    if ! SFTP put --localdir "${IPVS_COMMON_DIR}" --localfile GET_CURL_RESULT.sh --remotedir /tmp --node 4; then
        LOG_ERROR "SFTP put GET_CURL_RESULT.sh to node 4 failed"
        CHECK_RESULT 1 0 0 "SFTP put GET_CURL_RESULT.sh to node 4 failed"
        exit 1
    fi
    remote_cmd="sed -i 's/ipvs_vip/${ipvs_vip}/g' /tmp/GET_CURL_RESULT.sh;
    rm -f /tmp/result_curl.txt;
    bash -x /tmp/GET_CURL_RESULT.sh"
    if [ "${save_as}" != "result_curl.txt" ]; then
        remote_cmd="${remote_cmd}; mv /tmp/result_curl.txt /tmp/${save_as}"
    fi
    if ! P_SSH_CMD --node 4 --cmd "${remote_cmd}"; then
        LOG_ERROR "node 4: curl ${ipvs_vip} x6 failed to run"
        CHECK_RESULT 1 0 0 "node 4: curl ${ipvs_vip} x6 failed to run"
        exit 1
    fi
    fetch_curl_result "${save_as}" "./${save_as}" 4
    # 把 node4 上每次 curl 的退出码打进用例日志：结果为空时要能区分
    # "后端被防火墙挡住（curl rc=28/7）"和"结果文件根本没生成"。
    LOG_INFO "curl exit codes on node 4:$(printf '\n%s' "$(P_SSH_CMD --node 4 --cmd 'cat /tmp/result_curl.stderr' 2>&1)")"
}

# 用 firewalld 阻断指定 RS：起服务 → 断言真的 active → 有界等待 VIP 不再命中它。
# 227 实测 `systemctl start firewalld` 返回 0 后 2 秒，node2 仍被命中 3 次
# （固定 SLEEP_WAIT 2 把这当成"防火墙没生效"），同一轮 66 秒后 node2 变成 0 次、
# 此时 node3 才刚起完防火墙仍是 3 次 —— 生效有几十秒的滞后，固定 sleep 只是把
# 竞态记成功能失败。超时仍不生效时判红，并打印 firewall-cmd/systemctl 现场。
function block_rs_with_firewalld() {
    local node=$1 rs_ip=$2 waited=0 state hits=0
    if ! P_SSH_CMD --node "${node}" --cmd "systemctl start firewalld"; then
        LOG_ERROR "node ${node}: systemctl start firewalld failed"
        CHECK_RESULT 1 0 0 "node ${node}: systemctl start firewalld failed"
        exit 1
    fi
    state=$(P_SSH_CMD --node "${node}" --cmd "systemctl is-active firewalld")
    CHECK_RESULT "${state}" "active" 0 "node ${node}: firewalld is not active after start (state=${state})"
    while [ "${waited}" -lt "${IPVS_FIREWALLD_WAIT-120}" ]; do
        curl_vip_6 result_curl_firewalld.txt
        hits=$(grep -wcE "${rs_ip}" ./result_curl_firewalld.txt)
        if [ "${hits}" -eq 0 ]; then
            LOG_INFO "node ${node} (${rs_ip}) stopped answering through VIP ${waited}s after firewalld became active"
            rm -f ./result_curl_firewalld.txt
            return 0
        fi
        LOG_INFO "node ${node} (${rs_ip}) still answers through VIP (${hits}/6) after ${waited}s of firewalld, retrying"
        SLEEP_WAIT 5
        waited=$((waited + 5))
    done
    LOG_ERROR "node ${node} (${rs_ip}) still answers through VIP (${hits}/6) after ${waited}s of firewalld being active"
    P_SSH_CMD --node "${node}" --cmd "firewall-cmd --state; firewall-cmd --list-all; systemctl status firewalld --no-pager | head -n 20"
    P_SSH_CMD --node "${node}" --cmd "ip -o addr show; ip route show; ipvsadm -Ln 2>/dev/null | head -n 20"
    CHECK_RESULT "${hits}" 0 0 "node ${node} (${rs_ip}) still answers through VIP ${waited}s after firewalld became active"
    rm -f ./result_curl_firewalld.txt
    return 1
}

function build_env() {
    if grep cloudroot /etc/passwd;then
        LOG_INFO "Network support is unavailable in the CloudPods environment."
        exit 255
    fi
    IPVS_USED_IPS=""
    ipvs_vip=$(pick_unique_ip) || exit 1
    ipvs_ip1=$(pick_unique_ip) || exit 1
    ipvs_ip2=$(pick_unique_ip) || exit 1
    ipvs_ip3=$(pick_unique_ip) || exit 1
    ipvs_ip4=$(pick_unique_ip) || exit 1
    if [ "$(systemd-detect-virt)" = "qemu" ]; then
        eth_use1=${NODE1_NIC}
        eth_use2=${NODE2_NIC}
        eth_use3=${NODE3_NIC}
        eth_use4=${NODE4_NIC}	
    else
        eth_use1=$(NODE1_NIC | grep -v -E 'lo|bond|virbr|vnet|br\\[0-9\\]|docker|br-|veth|tun' | awk '{print $NF}')
        eth_use2=$(NODE2_NIC | grep -v -E 'lo|bond|virbr|vnet|br\\[0-9\\]|docker|br-|veth|tun' | awk '{print $NF}')
        eth_use3=$(NODE3_NIC | grep -v -E 'lo|bond|virbr|vnet|br\\[0-9\\]|docker|br-|veth|tun' | awk '{print $NF}')
        eth_use4=$(NODE4_NIC | grep -v -E 'lo|bond|virbr|vnet|br\\[0-9\\]|docker|br-|veth|tun' | awk '{print $NF}')
    fi
    ip addr add "$ipvs_ip1"/24 dev "${eth_use1}"
    P_SSH_CMD --node 2 --cmd "ip addr add $ipvs_ip2/24 dev ${eth_use2}"
    P_SSH_CMD --node 3 --cmd "ip addr add $ipvs_ip3/24 dev ${eth_use3}"
    P_SSH_CMD --node 4 --cmd "ip addr add $ipvs_ip4/24 dev ${eth_use4}"
    DNF_INSTALL "ipvsadm httpd firewalld procps"
    # RS 节点也要装 httpd：之前只给 node2/node3 装了 firewalld，httpd 依赖
    # LVS 脚本里的 dnf install 兜底，装不上时后端没有 80 端口，日志表现为
    # "RS server1 curl localhost is  error." 与 node4 上 curl (7) 全部失败。
    DNF_INSTALL "firewalld httpd" 2
    DNF_INSTALL "firewalld httpd" 3
    systemctl start httpd
    for rs_node in 2 3; do
        P_SSH_CMD --node "${rs_node}" --cmd "systemctl start httpd"
        rs_http_code=$(P_SSH_CMD --node "${rs_node}" --cmd "curl -sS -m 5 -o /dev/null -w '%{http_code}' http://localhost/")
        if [ "${rs_http_code}" != "200" ]; then
            LOG_ERROR "RS node ${rs_node}: httpd is not serving http://localhost/ (http_code=${rs_http_code})"
            P_SSH_CMD --node "${rs_node}" --cmd "systemctl status httpd --no-pager"
            CHECK_RESULT 1 0 0 "RS node ${rs_node}: httpd is not serving http://localhost/ (http_code=${rs_http_code})"
            exit 1
        fi
        LOG_INFO "RS node ${rs_node}: httpd answers http://localhost/ with 200"
    done
    systemctl stop firewalld
    #检查iptables-legacy规则是否有REJECT 规则，若存在需要临时放行http 80端口
    added_rule=0
    if command -v iptables-legacy >/dev/null 2>&1 && iptables-legacy -L INPUT -n | grep -q "REJECT.*icmp-host-prohibited"; then
         if ! iptables-legacy -L INPUT -n | grep "dpt:80"; then
	     echo "[*] Allowing HTTP (port 80)..."
	     iptables-legacy -I INPUT -p tcp --dport 80 -j ACCEPT
             added_rule=1
	 fi
    fi
    ipvsadm
    ipvsadm -C
}

function clean_tun_env() {
    # ip_forward 由 pre_test 改成 1，这里恢复成进入用例前的值，不能写死 0：
    # 宿主机本来就开着转发时，写 0 会把环境改坏（改系统状态必须 post 恢复）。
    if [ -n "${IPVS_IP_FORWARD_PRE-}" ]; then
        echo "${IPVS_IP_FORWARD_PRE}" >/proc/sys/net/ipv4/ip_forward
    else
        LOG_WARN "no saved /proc/sys/net/ipv4/ip_forward value; leaving it untouched"
    fi
    ip route del "$ipvs_vip"/32 dev tunl0 2>/dev/null || true
    ip addr del "$ipvs_vip"/32 dev tunl0 2>/dev/null || LOG_WARN "cleanup: VIP ${ipvs_vip}/32 is not on tunl0"
    modprobe -r ipip
    P_SSH_CMD --node 2 --cmd "bash -x /tmp/LVS_TUN_RIP_config.sh stop"
    P_SSH_CMD --node 3 --cmd "bash -x /tmp/LVS_TUN_RIP_config.sh stop"
}

function clean_env() {
    if grep cloudroot /etc/passwd;then
        LOG_INFO "Network support is unavailable in the CloudPods environment."
        exit 255
    fi
    systemctl start firewalld
    systemctl stop httpd
    ipvsadm -C
    #删除放行的http 80端口
    if  [ "$added_rule" -eq 1 ]; then
        echo "[*] delete HTTP (port 80)..."
        iptables-legacy -D INPUT -p tcp --dport 80 -j ACCEPT                                    
    fi 
    rm -rf /etc/sysconfig/ipvsadm ./result_*
    # VIP 挂在哪个设备由用例模式决定（DR/off_httpd/on_firewalld 在 NODE1_NIC，
    # TUN 在 tunl0），两处都试一次，缺了不当作失败。
    ip addr del "$ipvs_vip"/24 dev "${NODE1_NIC}" 2>/dev/null || true
    ip addr del "$ipvs_vip"/24 dev "${eth_use1}" 2>/dev/null || true
    ip addr del "$ipvs_vip"/32 dev tunl0 2>/dev/null || true
    DNF_REMOVE "$@"
    DNF_REMOVE 2 "firewalld httpd" || LOG_WARN "cleanup: DNF_REMOVE 2 firewalld httpd failed, rc=$?"
    DNF_REMOVE 3 "firewalld httpd" || LOG_WARN "cleanup: DNF_REMOVE 3 firewalld httpd failed, rc=$?"
    P_SSH_CMD --node 2 --cmd "
    bash -x /tmp/LVS_DR_RIP_config.sh stop;
    ip addr del $ipvs_ip2/24 dev ${eth_use2};"
    P_SSH_CMD --node 3 --cmd "
    bash -x /tmp/LVS_DR_RIP_config.sh stop;
    ip addr del $ipvs_ip3/24 dev ${eth_use3};"
    P_SSH_CMD --node 4 --cmd "
    rm -rf /tmp/GET_CURL_RESULT.sh /tmp/result_curl.txt /tmp/result_curl.stderr;
    ip addr del $ipvs_ip4/24 dev ${eth_use4}"
    ip addr del "$ipvs_ip1"/24 dev "${eth_use1}"
}
