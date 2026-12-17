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
# @Desc      :   test-network link down on node 2, management link stays reachable, then recovery
# @TC        :   TC-TR-0010-06
# @Upstream  :   testcases/functional/network/TC-TR-0010-06.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# node 1 runs this case and observes node 2 over two links:
#   - management link (NODE2_IPV4) is never touched: it carries ssh,
#   - test link (extra NIC on both nodes, 192.168.98.0/24) is the one brought down.
# A single-NIC machine would mean cutting the control plane, so that is a hard error.
TEST_DIR="/tmp/oe_test_network_link_down"
NODE=2
TEST_PREFIX="192.168.98"
NODE1_ADDR="${TEST_PREFIX}.1"
NODE2_ADDR="${TEST_PREFIX}.2"

function node_cmd() {
    P_SSH_CMD --node "${NODE}" --cmd "$1"
}

function packet_loss() {
    ping -c 4 -W 2 "$1" 2>/dev/null | grep -oE '[0-9]+% packet loss' | awk '{print $1}'
}

function restore_nic() {
    # usage: restore_nic <nic> <node> <original "addr/prefix" list>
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
        LOG_ERROR "missing 2-machine environment: NODE2_IPV4 is empty, TC-TR-0010-06 needs node2 as the link-down target."
        exit 255
    fi

    NIC1=$(TEST_NIC 1 | awk '{print $1}')
    NIC2=$(TEST_NIC 2 | awk '{print $1}')
    LOG_INFO "node1 test NIC '${NIC1}', node2 test NIC '${NIC2}', node2 management address ${NODE2_IPV4}"
    if [ -z "${NIC1}" ] || [ -z "${NIC2}" ]; then
        LOG_ERROR "TC-TR-0010-06 needs a test NIC on both nodes in addition to the management NIC, got node1='${NIC1}' node2='${NIC2}'; taking down the only link would cut the control plane."
        exit 1
    fi
    if [ -n "${NODE1_NIC:-}" ] && [ "${NIC1}" = "${NODE1_NIC}" ]; then
        LOG_ERROR "node1 test NIC resolved to the management NIC '${NIC1}'; refusing to take the control plane down."
        exit 1
    fi
    if [ -n "${NODE2_NIC:-}" ] && [ "${NIC2}" = "${NODE2_NIC}" ]; then
        LOG_ERROR "node2 test NIC resolved to the management NIC '${NIC2}'; refusing to take the control plane down."
        exit 1
    fi

    NIC1_ORIG=$(ip -4 -o addr show dev "${NIC1}" 2>/dev/null | awk '{print $4}')
    NIC2_ORIG=$(node_cmd "ip -4 -o addr show dev ${NIC2}" | awk '{print $4}')
    LOG_INFO "original addresses: node1 ${NIC1}=[${NIC1_ORIG}] node2 ${NIC2}=[${NIC2_ORIG}]"

    # Keep NetworkManager away from the two test NICs while the case sets addresses by hand.
    if command -v nmcli >/dev/null 2>&1; then
        nmcli device set "${NIC1}" managed no >/dev/null 2>&1
    fi
    node_cmd "command -v nmcli >/dev/null 2>&1 && nmcli device set ${NIC2} managed no" >/dev/null 2>&1

    ip link set "${NIC1}" up
    ip addr flush dev "${NIC1}"
    ip addr add "${NODE1_ADDR}/24" dev "${NIC1}"
    node_cmd "ip link set ${NIC2} up; ip addr flush dev ${NIC2}; ip addr add ${NODE2_ADDR}/24 dev ${NIC2}"
    LOG_INFO "test link: node1 ${NIC1}=${NODE1_ADDR}/24, node2 ${NIC2}=${NODE2_ADDR}/24"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    loss_before=$(packet_loss "${NODE2_ADDR}")
    loss_uplink=$(packet_loss "${NODE2_IPV4}")
    test "${loss_before}" = "0%" && test "${loss_uplink}" = "0%"
    CHECK_RESULT $? 0 0 "test link is not healthy before the failure injection: node2_test_loss='${loss_before}' node2_mgmt_loss='${loss_uplink}'"

    node_cmd "ip link set ${NIC2} down" >"${TEST_DIR}/link-down.log" 2>&1
    down_cmd_rc=$?
    sleep 2
    loss_down=$(packet_loss "${NODE2_ADDR}")
    test "${down_cmd_rc}" -eq 0 && test "${loss_down}" = "100%"
    CHECK_RESULT $? 0 0 "node2 test link ${NIC2} is still reachable after 'ip link set down': down_cmd_rc=${down_cmd_rc} loss='${loss_down}'"

    loss_mgmt_still=$(packet_loss "${NODE2_IPV4}")
    node_cmd "true" >/dev/null 2>&1
    mgmt_ssh_rc=$?
    test "${loss_mgmt_still}" = "0%" && test "${mgmt_ssh_rc}" -eq 0
    CHECK_RESULT $? 0 0 "management link to node2 broke while only the test link was down: mgmt_loss='${loss_mgmt_still}' ssh_rc=${mgmt_ssh_rc}"

    node_cmd "ip link set ${NIC2} up" >"${TEST_DIR}/link-up.log" 2>&1
    up_cmd_rc=$?
    loss_after=""
    for _ in $(seq 1 15); do
        loss_after=$(packet_loss "${NODE2_ADDR}")
        test "${loss_after}" = "0%" && break
        sleep 1
    done
    test "${up_cmd_rc}" -eq 0 && test "${loss_after}" = "0%"
    CHECK_RESULT $? 0 0 "test link did not recover after 'ip link set up': up_cmd_rc=${up_cmd_rc} loss='${loss_after}' (was '${loss_down}' while down)"

    loss_uplink_after=$(packet_loss "${NODE2_IPV4}")
    test "${loss_uplink_after}" = "0%"
    CHECK_RESULT $? 0 0 "management link to node2 is not healthy after the recovery: mgmt_loss='${loss_uplink_after}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${NODE2_IPV4:-}" ]; then
        if [ -n "${NIC2:-}" ]; then
            node_cmd "ip link set ${NIC2} up" >/dev/null 2>&1
            node_cmd "nmcli device set ${NIC2} managed yes" >/dev/null 2>&1
        fi
    fi
    if [ -n "${NIC1:-}" ] && command -v nmcli >/dev/null 2>&1; then
        nmcli device set "${NIC1}" managed yes >/dev/null 2>&1
    fi
    [ -n "${NODE2_IPV4:-}" ] && [ -n "${NIC2:-}" ] && restore_nic "${NIC2}" "${NODE}" "${NIC2_ORIG}"
    [ -n "${NIC1:-}" ] && restore_nic "${NIC1}" 1 "${NIC1_ORIG}"
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
