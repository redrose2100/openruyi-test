#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   DHCP client on node 2 obtains a lease from a dnsmasq server on node 1, across a reboot
# @TC        :   TC-TR-0010-02
# @Upstream  :   testcases/functional/network/TC-TR-0010-02.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# node 1 runs this case and is the DHCP server; node 2 is the DHCP client and is
# rebooted in between. The two machines talk over their extra (test) NIC, which is
# a separate L2 segment from the management network used for ssh.
EXECUTE_T=25m
TEST_DIR="/tmp/oe_test_network_dhcp"
NODE=2
NIC_PREFIX="192.168.99"
NIC_PREFIX_RE="192\\.168\\.99"
SERVER_ADDR="${NIC_PREFIX}.1"
DHCP_RANGE="${NIC_PREFIX}.100,${NIC_PREFIX}.150"
CON_NAME="ruyi-dhcp"

function node_cmd() {
    P_SSH_CMD --node "${NODE}" --cmd "$1"
}

# node_cmd 走 SSH 包装层，包装层自身的诊断行会混进同一条流；只从
# "inet <addr>/<prefix>" 里取地址，避免把命令行碎片当成地址参与比较。
function nic_addr_set() {
    grep -oE 'inet [0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+' "$1" 2>/dev/null |
        awk '{print $2}' | sort -u | tr '\n' ' '
}

function node_boot_id() {
    node_cmd "cat /proc/sys/kernel/random/boot_id"
}

# 用例剩余预算（秒）。mugen.sh 由用例声明的时长归一后导出绝对 deadline；没有该变量时返回 1。
function remaining_budget() {
    local deadline=${_MUGEN_CASE_DEADLINE_EPOCH:-} left
    printf '%s' "${deadline}" | grep -qE '^[0-9]+$' || return 1
    left=$((deadline - $(date +%s)))
    [ "${left}" -lt 0 ] && left=0
    printf '%s' "${left}"
}

# 把一步等待夹到剩余预算里，并给收尾动作/断言留出 reserve 秒。
function clamp_wait() {
    local want=$1 reserve=${2:-120} left
    if ! left=$(remaining_budget); then
        printf '%s' "${want}"
        return 0
    fi
    left=$((left - reserve))
    [ "${left}" -lt 1 ] && left=1
    [ "${want}" -gt "${left}" ] && want=${left}
    printf '%s' "${want}"
}

# Prints the new boot id once node 2 reports one that differs from $1, returns 1 on timeout.
# 按墙钟判超时：旧实现的"waited += 2"计数在 node2 不可达时每轮要花 30s 建连超时。
function wait_boot_id_change() {
    local before=$1
    local timeout=${2:-120}
    local end
    local after=""

    end=$(($(date +%s) + timeout))
    while [ "$(date +%s)" -lt "${end}" ]; do
        after=$(node_boot_id 2>/dev/null)
        if [ -n "${after}" ] && [ "${after}" != "${before}" ]; then
            printf '%s' "${after}"
            return 0
        fi
        sleep 2
    done
    return 1
}

# node 是否已经不可 ssh。用 ssh 探活而不是 ping：ping 失败可能只是 icmp 被禁/本机无
# 到 node2 的路由，那会把"从没重启"误判成"已下电"（reboot 前已证明 ssh 可用）。
function wait_node_down() {
    local timeout=${1:-300}
    local end

    end=$(($(date +%s) + timeout))
    while [ "$(date +%s)" -lt "${end}" ]; do
        node_cmd "true" >/dev/null 2>&1 || return 0
        sleep 2
    done
    LOG_ERROR "node2 (${NODE2_IPV4}) still answered ssh ${timeout}s after the reboot was issued"
    return 1
}

function node2_lease_addr() {
    node_cmd "ip -4 -o addr show dev ${NIC2}"
}

function activate_dhcp_client() {
    node_cmd "nmcli connection up ${CON_NAME}" >"${TEST_DIR}/nmcli-up.log" 2>&1
    local rc=$?
    LOG_INFO "node2 nmcli connection up ${CON_NAME} rc=${rc}: $(tail -n 3 "${TEST_DIR}/nmcli-up.log" | tr '\n' '|')"
    return "${rc}"
}

function stop_dnsmasq() {
    if [ -n "${TEST_DIR:-}" ] && [ -f "${TEST_DIR}/dnsmasq.pid" ]; then
        proc_kill_pids "$(cat "${TEST_DIR}/dnsmasq.pid" 2>/dev/null)"
        rm -f "${TEST_DIR}/dnsmasq.pid"
    fi
}

function restore_nic() {
    # usage: restore_nic <nic> <node> <original "addr/prefix" newline list>
    local nic=$1
    local node=$2
    local orig=$3
    local one

    if [ "${node}" -eq 1 ]; then
        ip link set "${nic}" up >/dev/null 2>&1
        ip addr flush dev "${nic}" >/dev/null 2>&1
    else
        node_cmd "ip link set ${nic} up; ip addr flush dev ${nic}" >/dev/null 2>&1
    fi
    for one in ${orig}; do
        if [ "${node}" -eq 1 ]; then
            ip addr add "${one}" dev "${nic}" >/dev/null 2>&1
        else
            node_cmd "ip addr add ${one} dev ${nic}" >/dev/null 2>&1
        fi
    done
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ -z "${NODE2_IPV4:-}" ]; then
        LOG_ERROR "missing 2-machine environment: NODE2_IPV4 is empty, TC-TR-0010-02 needs node2 as the DHCP client."
        exit 255
    fi

    DNF_INSTALL "dnsmasq"
    rpm -q dnsmasq >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "dnsmasq is required as the DHCP server for this case but is not installed"
    LOG_INFO "dnsmasq: $(command -v dnsmasq) $(dnsmasq --version | head -n 1)"

    NIC1=$(TEST_NIC 1 | awk '{print $1}')
    NIC2=$(TEST_NIC 2 | awk '{print $1}')
    LOG_INFO "node1 test NIC '${NIC1}', node2 test NIC '${NIC2}', node2 management address ${NODE2_IPV4}"
    if [ -z "${NIC1}" ] || [ -z "${NIC2}" ]; then
        LOG_ERROR "TC-TR-0010-02 needs a test NIC on both nodes in addition to the management NIC, got node1='${NIC1}' node2='${NIC2}'; refusing to serve DHCP on the management link."
        exit 1
    fi
    if [ -n "${NODE2_NIC:-}" ] && [ "${NIC2}" = "${NODE2_NIC}" ]; then
        LOG_ERROR "node2 test NIC resolved to the management NIC '${NIC2}'; refusing to reconfigure the management link."
        exit 1
    fi

    # nmcli 属于发版自带 NetworkManager：node2 上没有它是产品缺陷，必须判红而不是跳过。
    node_cmd "command -v nmcli" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "node2 has no nmcli (NetworkManager shipped with the image is missing or broken)"
    if ! node_cmd "command -v nmcli" >/dev/null 2>&1; then
        LOG_ERROR "the DHCP client side cannot be exercised: node2 has no NetworkManager/nmcli"
        exit 1
    fi

    # 原始状态：rc 要单独判（`node_cmd ... | awk` 的 rc 是 awk 的，会把 ssh/远端失败吞掉），
    # 拿不到原始地址集就不许 flush 网卡，否则 post 再也恢复不回去。
    node_cmd "ip -4 -o addr show dev ${NIC2}" >"${TEST_DIR}/nic2-orig.log" 2>&1
    nic2_orig_rc=$?
    NIC2_ORIG=$(nic_addr_set "${TEST_DIR}/nic2-orig.log")
    node_cmd "test -e /sys/class/net/${NIC2}" >/dev/null 2>&1
    nic2_exists_rc=$?
    test "${nic2_orig_rc}" -eq 0 && test "${nic2_exists_rc}" -eq 0
    CHECK_RESULT $? 0 0 "cannot read the original state of node2's ${NIC2} (rc=${nic2_orig_rc}, exists_rc=${nic2_exists_rc}): $(cat "${TEST_DIR}/nic2-orig.log")"
    if [ "${nic2_orig_rc}" -ne 0 ] || [ "${nic2_exists_rc}" -ne 0 ]; then
        LOG_ERROR "refusing to reconfigure node2's ${NIC2} without its original address set"
        exit 1
    fi

    NIC1_ORIG=$(ip -4 -o addr show dev "${NIC1}" 2>/dev/null | awk '{print $4}')
    LOG_INFO "original addresses: node1 ${NIC1}=[${NIC1_ORIG}] node2 ${NIC2}=[${NIC2_ORIG}]"

    cat >"${TEST_DIR}/dnsmasq.conf" <<EOF
interface=${NIC1}
bind-dynamic
port=0
dhcp-range=${DHCP_RANGE},255.255.255.0,1h
dhcp-option=3
dhcp-option=6
dhcp-leasefile=${TEST_DIR}/dnsmasq.leases
dhcp-lease-max=20
pid-file=${TEST_DIR}/dnsmasq.pid
log-dhcp
log-facility=${TEST_DIR}/dnsmasq.log
EOF

    ip link set "${NIC1}" up
    ip addr flush dev "${NIC1}"
    ip addr add "${SERVER_ADDR}/24" dev "${NIC1}"
    ip -4 -o addr show dev "${NIC1}" | awk '{print $4}' | grep -qx "${SERVER_ADDR}/24"
    CHECK_RESULT $? 0 0 "cannot put ${SERVER_ADDR}/24 on the server NIC ${NIC1}: $(ip -4 -o addr show dev "${NIC1}" 2>&1)"
    dnsmasq --conf-file="${TEST_DIR}/dnsmasq.conf"
    dnsmasq_rc=$?
    LOG_INFO "dnsmasq on ${NIC1} (${SERVER_ADDR}) rc=${dnsmasq_rc}"
    if [ "${dnsmasq_rc}" -ne 0 ]; then
        LOG_ERROR "dnsmasq failed to start with rc=${dnsmasq_rc}"
        exit 1
    fi

    node_cmd "nmcli device set ${NIC2} managed yes" >/dev/null 2>&1
    node_cmd "nmcli connection delete ${CON_NAME}" >/dev/null 2>&1
    node_cmd "nmcli connection add type ethernet ifname ${NIC2} con-name ${CON_NAME} ipv4.method auto ipv6.method disabled connection.autoconnect no" >"${TEST_DIR}/nmcli-add.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "node2 failed to define the DHCP connection ${CON_NAME} on ${NIC2}: $(tail -n 5 "${TEST_DIR}/nmcli-add.log" | tr '\n' '|')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    activate_dhcp_client
    CHECK_RESULT $? 0 0 "node2 failed to activate the DHCP connection ${CON_NAME} on ${NIC2}: $(tail -n 5 "${TEST_DIR}/nmcli-up.log" | tr '\n' '|')"

    lease_before=$(node2_lease_addr)
    printf '%s\n' "${lease_before}" | grep -qE "inet ${NIC_PREFIX_RE}\.(1[0-4][0-9]|150)/"
    CHECK_RESULT $? 0 0 "node2 did not obtain a DHCP address in ${DHCP_RANGE} on ${NIC2}: '${lease_before}'"
    # dnsmasq 的 lease 文件按 "过期时刻 MAC IP 主机名 client-id" 排列；先按 lease 行的
    # 第三列判地址在池内，避免用一句自由文本判断。
    awk -v re="^${NIC_PREFIX_RE}\\.(1[0-4][0-9]|150)$" 'NF >= 3 && $3 ~ re { found = 1 } END { exit(found ? 0 : 1) }' "${TEST_DIR}/dnsmasq.leases"
    CHECK_RESULT $? 0 0 "the dnsmasq lease file on node1 records no address in ${DHCP_RANGE}: '$(cat "${TEST_DIR}/dnsmasq.leases" 2>/dev/null)'"

    boot_id_before=$(node_boot_id)
    test -n "${boot_id_before}"
    CHECK_RESULT $? 0 0 "node2 returned no boot id before the reboot"

    node_cmd "reboot" >"${TEST_DIR}/reboot.log" 2>&1
    reboot_rc=$?
    LOG_INFO "reboot rc=${reboot_rc} (non-zero is normal when the connection drops): $(tail -n 3 "${TEST_DIR}/reboot.log" | tr '\n' '|')"
    sleep 5
    # 三条等待按剩余预算夹紧：固定 300+600+120 会超过用例声明的时长，用例被外层 SIGTERM
    # 杀掉，失败原因被记成超时而不是"node2 没重启/没回来"。
    down_timeout=$(clamp_wait 180 240)
    wait_node_down "${down_timeout}"
    down_rc=$?
    wait_timeout=$(clamp_wait 300 150)
    REMOTE_REBOOT_WAIT "${NODE}" "${wait_timeout}"
    wait_rc=$?
    test "${down_rc}" -eq 0 && test "${wait_rc}" -eq 0
    CHECK_RESULT $? 0 0 "node2 never went down or never came back after the reboot: down_rc=${down_rc} wait_rc=${wait_rc} timeouts=${down_timeout}s/${wait_timeout}s"

    boot_timeout=$(clamp_wait 120 90)
    boot_id_after=$(wait_boot_id_change "${boot_id_before}" "${boot_timeout}")
    CHECK_RESULT $? 0 0 "node2 boot id did not change within ${boot_timeout}s (still '${boot_id_before}'), the reboot command did not take effect"

    activate_dhcp_client
    CHECK_RESULT $? 0 0 "node2 failed to activate the DHCP connection ${CON_NAME} on ${NIC2} after the reboot: $(tail -n 5 "${TEST_DIR}/nmcli-up.log" | tr '\n' '|')"

    lease_after=$(node2_lease_addr)
    printf '%s\n' "${lease_after}" | grep -qE "inet ${NIC_PREFIX_RE}\.(1[0-4][0-9]|150)/"
    CHECK_RESULT $? 0 0 "node2 did not obtain a DHCP address in ${DHCP_RANGE} on ${NIC2} after the reboot: '${lease_after}'"

    # 恢复判在 run_test 里：CASE_RESULT 在 post_test 之前就固定了退出码，post 里的
    # CHECK_RESULT 无法影响判定结论。
    node_cmd "nmcli connection down ${CON_NAME}" >/dev/null 2>&1
    node_cmd "nmcli connection delete ${CON_NAME}" >/dev/null 2>&1
    restore_nic "${NIC2}" "${NODE}" "${NIC2_ORIG}"
    node_cmd "ip -4 -o addr show dev ${NIC2}" >"${TEST_DIR}/nic2-restored.log" 2>&1
    nic2_restore_rc=$?
    restored_addrs=$(nic_addr_set "${TEST_DIR}/nic2-restored.log")
    orig_addrs=$(printf '%s\n' "${NIC2_ORIG}" | tr ' ' '\n' | grep -v '^$' | sort -u | tr '\n' ' ')
    test "${nic2_restore_rc}" -eq 0 && test "${restored_addrs}" = "${orig_addrs}"
    CHECK_RESULT $? 0 0 "node2's ${NIC2} was not restored to its original addresses: rc=${nic2_restore_rc} now='${restored_addrs}' original='${orig_addrs}'"
    node_cmd "nmcli device set ${NIC2} managed yes" >/dev/null 2>&1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${NODE2_IPV4:-}" ] && [ -n "${CON_NAME:-}" ]; then
        node_cmd "nmcli connection down ${CON_NAME}" >/dev/null 2>&1
        node_cmd "nmcli connection delete ${CON_NAME}" >/dev/null 2>&1
    fi
    if [ -n "${NODE2_IPV4:-}" ] && [ -n "${NIC2:-}" ] && [ -n "${NIC2_ORIG+x}" ]; then
        restore_nic "${NIC2}" "${NODE}" "${NIC2_ORIG}"
        node_cmd "nmcli device set ${NIC2} managed yes" >/dev/null 2>&1
    fi
    stop_dnsmasq
    if [ -n "${NIC1:-}" ]; then
        restore_nic "${NIC1}" 1 "${NIC1_ORIG}"
    fi
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
