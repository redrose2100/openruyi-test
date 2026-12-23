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
# @Desc      :   connectivity baseline and veth link failure recovery
# @TC        :   TC-TR-0010-03
# @Upstream  :   testcases/functional/network/TC-TR-0010-03.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_network_link"
NS="ruyi-link-ns"
VETH_HOST="ruyi-veth0"
VETH_NS="ruyi-veth1"
IP_HOST="192.0.2.1"
IP_NS="192.0.2.2"

function packet_loss() {
    ping -c 4 -W 2 "$1" 2>/dev/null | grep -oE '[0-9]+% packet loss' | awk '{print $1}'
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "iproute2 iputils"
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    # NetworkManager 是发版自带服务：起不来/没启用属于产品缺陷，必须判红，
    # 不能按"环境不具备"跳过（本用例第 5 条断言正是判它在测试期间没有重启）。
    nm_state=$(systemctl is-active NetworkManager 2>/dev/null)
    test "${nm_state}" = "active"
    CHECK_RESULT $? 0 0 "NetworkManager is not active (state='${nm_state}'), expected 'active'"
    if [ "${nm_state}" != "active" ]; then
        LOG_ERROR "NetworkManager state '${nm_state}' makes the service-state check unevaluable, stop here"
        exit 1
    fi
    GATEWAY=$(ip route | awk '/^default/ {print $3; exit}')
    if [ -z "${GATEWAY}" ]; then
        LOG_WARN "skip: no default route/gateway on this host"
        exit 255
    fi
    PEER=${PEER:-$(ip neigh | awk '$NF ~ /REACHABLE|STALE|DELAY/ {print $1}' | grep -vE "^${GATEWAY}$" | head -n 1)}
    if [ -z "${PEER}" ]; then
        LOG_WARN "skip: no neighbour peer found for the connectivity baseline"
        exit 255
    fi
    systemctl show -p MainPID -p ActiveEnterTimestamp NetworkManager >"${TEST_DIR}/nm.before" 2>/dev/null
    nm_show_rc=$?
    # 空文件（或只有报错）会让第 5 条断言的 diff 变成"空 == 空"而恒真，先证明基线采到了。
    test "${nm_show_rc}" -eq 0 && test -s "${TEST_DIR}/nm.before" && grep -q '^MainPID=' "${TEST_DIR}/nm.before"
    CHECK_RESULT $? 0 0 "cannot record the NetworkManager baseline: rc=${nm_show_rc} content='$(cat "${TEST_DIR}/nm.before" 2>/dev/null)'"
    LOG_INFO "gateway=${GATEWAY} peer=${PEER}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: gateway and peer are reachable with 0% loss.
    gateway_loss=$(packet_loss "${GATEWAY}")
    peer_loss=$(packet_loss "${PEER}")
    test "${gateway_loss}" = "0%" && test "${peer_loss}" = "0%"
    CHECK_RESULT $? 0 0 "baseline connectivity failed: gateway_loss='${gateway_loss}' peer_loss='${peer_loss}'"

    # Expected result 2: the namespace and veth pair are up and ping each other with 0% loss.
    ip netns add "${NS}" &&
        ip link add "${VETH_HOST}" type veth peer name "${VETH_NS}" &&
        ip link set "${VETH_NS}" netns "${NS}" &&
        ip addr add "${IP_HOST}/24" dev "${VETH_HOST}" &&
        ip link set "${VETH_HOST}" up &&
        ip netns exec "${NS}" ip addr add "${IP_NS}/24" dev "${VETH_NS}" &&
        ip netns exec "${NS}" ip link set lo up &&
        ip netns exec "${NS}" ip link set "${VETH_NS}" up
    setup_rc=$?
    from_ns_loss=$(ip netns exec "${NS}" ping -c 4 -W 2 "${IP_HOST}" 2>/dev/null | grep -oE '[0-9]+% packet loss' | awk '{print $1}')
    from_host_loss=$(ping -c 4 -W 2 "${IP_NS}" 2>/dev/null | grep -oE '[0-9]+% packet loss' | awk '{print $1}')
    test "${setup_rc}" -eq 0 && test "${from_ns_loss}" = "0%" && test "${from_host_loss}" = "0%"
    CHECK_RESULT $? 0 0 "namespace/veth setup failed: rc=${setup_rc} ns_loss='${from_ns_loss}' host_loss='${from_host_loss}'"

    # Expected result 3: with veth0 down, the peer is 100% unreachable.
    ip link set "${VETH_HOST}" down
    down_loss=$(ip netns exec "${NS}" ping -c 4 -W 1 "${IP_HOST}" 2>/dev/null | grep -oE '[0-9]+% packet loss' | awk '{print $1}')
    test "${down_loss}" = "100%"
    CHECK_RESULT $? 0 0 "expected 100% loss after link down, got '${down_loss}'"

    # Expected result 4: after link up, connectivity recovers to 0% loss without intervention.
    ip link set "${VETH_HOST}" up
    sleep 3
    up_loss=$(ip netns exec "${NS}" ping -c 4 -W 2 "${IP_HOST}" 2>/dev/null | grep -oE '[0-9]+% packet loss' | awk '{print $1}')
    test "${up_loss}" = "0%"
    CHECK_RESULT $? 0 0 "connectivity did not recover, loss='${up_loss}'"

    # Expected result 5: NetworkManager state is unchanged, i.e. it did not restart.
    systemctl show -p MainPID -p ActiveEnterTimestamp NetworkManager >"${TEST_DIR}/nm.after" 2>/dev/null
    nm_after_rc=$?
    test "${nm_after_rc}" -eq 0 && test -s "${TEST_DIR}/nm.after" &&
        diff -q "${TEST_DIR}/nm.before" "${TEST_DIR}/nm.after" >/dev/null
    CHECK_RESULT $? 0 0 "NetworkManager state could not be compared (rc=${nm_after_rc}), or it restarted during the test: $(diff -u "${TEST_DIR}/nm.before" "${TEST_DIR}/nm.after" 2>&1)"

    # Expected result 6: namespace/veth are gone, the default route exists and the gateway is reachable.
    ip netns del "${NS}"
    ip link show "${VETH_HOST}" >"${TEST_DIR}/veth.log" 2>&1
    veth_present=$?
    default_route=$(ip route | awk '/^default/ {print $3; exit}')
    gateway_loss=$(packet_loss "${GATEWAY}")
    test "${veth_present}" -ne 0 && test "${default_route}" = "${GATEWAY}" && test "${gateway_loss}" = "0%"
    CHECK_RESULT $? 0 0 "cleanup mismatch: veth_rc=${veth_present} gateway='${default_route}' loss='${gateway_loss}'"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VETH_HOST}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
