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
    echo "0" >/proc/sys/net/ipv4/ip_forward
    ip route del "$ipvs_vip"/32 dev tunl0 2>/dev/null || true
    ip addr del "$ipvs_vip"/24 dev tunl0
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
    ip addr del "$ipvs_vip"/24 dev "${NODE1_NIC}"
    DNF_REMOVE "$@"
    DNF_REMOVE 2 "firewalld httpd" || LOG_WARN "cleanup: DNF_REMOVE 2 firewalld httpd failed, rc=$?"
    DNF_REMOVE 3 "firewalld httpd" || LOG_WARN "cleanup: DNF_REMOVE 3 firewalld httpd failed, rc=$?"
    P_SSH_CMD --node 2 --cmd "
    bash -x /tmp/LVS_DR_RIP_config.sh stop;
    ip addr del $ipvs_ip2/24 dev ${eth_use2};"
    P_SSH_CMD --node 3 --cmd "
    bash -x /tmp/LVS_DR_RIP_config.sh stop;
    ip addr del $ipvs_ip3/24 dev ${eth_use2};"
    P_SSH_CMD --node 4 --cmd "
    rm -rf /tmp/GET_CURL_RESULT.sh /tmp/result_curl.txt;
    ip addr del $ipvs_ip4/24 dev ${eth_use2}"
    ip addr del "$ipvs_ip1"/24 dev "${eth_use1}"
}
