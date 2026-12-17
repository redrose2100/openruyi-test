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
TEST_DIR="/tmp/oe_test_network_dhcp"
NODE=2
NIC_PREFIX="192.168.99"
SERVER_ADDR="${NIC_PREFIX}.1"
DHCP_RANGE="${NIC_PREFIX}.100,${NIC_PREFIX}.150"
CON_NAME="ruyi-dhcp"

function node_cmd() {
    P_SSH_CMD --node "${NODE}" --cmd "$1"
}

function node_boot_id() {
    node_cmd "cat /proc/sys/kernel/random/boot_id"
}

# Prints the new boot id once node 2 reports one that differs from $1, returns 1 on timeout.
function wait_boot_id_change() {
    local before=$1
    local timeout=${2:-120}
    local waited=0
    local after=""

    while [ "${waited}" -lt "${timeout}" ]; do
        after=$(node_boot_id 2>/dev/null)
        if [ -n "${after}" ] && [ "${after}" != "${before}" ]; then
            printf '%s' "${after}"
            return 0
        fi
        sleep 2
        waited=$((waited + 2))
    done
    return 1
}

function wait_node_down() {
    local timeout=${1:-300}
    local waited=0

    while [ "${waited}" -lt "${timeout}" ]; do
        ping -c 1 -w 1 "${NODE2_IPV4}" >/dev/null 2>&1 || return 0
        sleep 1
        waited=$((waited + 1))
    done
    LOG_ERROR "node2 (${NODE2_IPV4}) was still answering ping ${timeout}s after the reboot was issued"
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

    NIC1_ORIG=$(ip -4 -o addr show dev "${NIC1}" 2>/dev/null | awk '{print $4}')
    NIC2_ORIG=$(node_cmd "ip -4 -o addr show dev ${NIC2}" | awk '{print $4}')
    LOG_INFO "original addresses: node1 ${NIC1}=[${NIC1_ORIG}] node2 ${NIC2}=[${NIC2_ORIG}]"

    if ! node_cmd "command -v nmcli" >/dev/null 2>&1; then
        LOG_WARN "skip: nmcli (NetworkManager) is not installed on node2; the DHCP client side cannot be exercised without downloading packages"
        exit 255
    fi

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
    printf '%s\n' "${lease_before}" | grep -qE "inet ${NIC_PREFIX}\.[0-9]+/"
    CHECK_RESULT $? 0 0 "node2 did not obtain a ${NIC_PREFIX}.x address over DHCP on ${NIC2}: '${lease_before}'"
    grep -qE "^[0-9]+ [0-9a-f:]+ ${NIC_PREFIX}\." "${TEST_DIR}/dnsmasq.leases"
    CHECK_RESULT $? 0 0 "the dnsmasq lease file on node1 records no ${NIC_PREFIX}.x lease: '$(cat "${TEST_DIR}/dnsmasq.leases" 2>/dev/null)'"

    boot_id_before=$(node_boot_id)
    test -n "${boot_id_before}"
    CHECK_RESULT $? 0 0 "node2 returned no boot id before the reboot"

    node_cmd "reboot" >"${TEST_DIR}/reboot.log" 2>&1
    sleep 5
    wait_node_down 300
    down_rc=$?
    REMOTE_REBOOT_WAIT "${NODE}" 600
    wait_rc=$?
    test "${down_rc}" -eq 0 && test "${wait_rc}" -eq 0
    CHECK_RESULT $? 0 0 "node2 never went down or never came back after the reboot: down_rc=${down_rc} wait_rc=${wait_rc}"

    boot_id_after=$(wait_boot_id_change "${boot_id_before}" 120)
    CHECK_RESULT $? 0 0 "node2 boot id did not change (still '${boot_id_before}'), the reboot command did not take effect"

    activate_dhcp_client
    CHECK_RESULT $? 0 0 "node2 failed to activate the DHCP connection ${CON_NAME} on ${NIC2} after the reboot: $(tail -n 5 "${TEST_DIR}/nmcli-up.log" | tr '\n' '|')"

    lease_after=$(node2_lease_addr)
    printf '%s\n' "${lease_after}" | grep -qE "inet ${NIC_PREFIX}\.[0-9]+/"
    CHECK_RESULT $? 0 0 "node2 did not obtain a ${NIC_PREFIX}.x address over DHCP on ${NIC2} after the reboot: '${lease_after}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${NODE2_IPV4:-}" ] && [ -n "${CON_NAME:-}" ]; then
        node_cmd "nmcli connection down ${CON_NAME}" >/dev/null 2>&1
        node_cmd "nmcli connection delete ${CON_NAME}" >/dev/null 2>&1
    fi
    if [ -n "${NODE2_IPV4:-}" ] && [ -n "${NIC2:-}" ]; then
        node_cmd "nmcli device set ${NIC2} managed yes" >/dev/null 2>&1
        restore_nic "${NIC2}" "${NODE}" "${NIC2_ORIG}"
    fi
    stop_dnsmasq
    if [ -n "${NIC1:-}" ]; then
        restore_nic "${NIC1}" 1 "${NIC1_ORIG}"
    fi
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
