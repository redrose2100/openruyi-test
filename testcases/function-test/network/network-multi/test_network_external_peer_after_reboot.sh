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
# @Desc      :   node 2 reaches an external peer hosted on node 1 after a reboot
# @TC        :   TC-TR-0010-04
# @Upstream  :   testcases/functional/network/TC-TR-0010-04.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# node 1 runs this case and hosts the "external peer" (a throwaway HTTP server);
# node 2 is the rebooted client. Both assertions (before and after the reboot)
# talk to node 1 over the network, which is what the case is about.
EXECUTE_T=20m
TEST_DIR="/tmp/oe_test_network_external_peer"
NODE=2
PEER_MARKER="openruyi external peer marker"
PEER_PORT=""

function node_cmd() {
    P_SSH_CMD --node "${NODE}" --cmd "$1"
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

function stop_peer() {
    if [ -n "${PEER_PID:-}" ] && kill -0 "${PEER_PID}" 2>/dev/null; then
        kill "${PEER_PID}" 2>/dev/null
        sleep 1
    fi
    if [ -n "${PEER_PORT:-}" ]; then
        proc_kill_pids "$(proc_pids_by_cmdline "http.server ${PEER_PORT}")"
    fi
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/peer"
    if [ -z "${NODE2_IPV4:-}" ]; then
        LOG_ERROR "missing 2-machine environment: NODE2_IPV4 is empty, TC-TR-0010-04 needs node2 as the rebooted client."
        exit 255
    fi
    DNF_INSTALL "curl" 2

    NODE1_ADDR=$(ip route get "${NODE2_IPV4}" 2>/dev/null | awk '{for (i = 1; i <= NF; i++) if ($i == "src") {print $(i + 1); exit}}')
    if [ -z "${NODE1_ADDR}" ]; then
        NODE1_ADDR="${NODE1_IPV4:-}"
    fi
    if [ -z "${NODE1_ADDR}" ]; then
        LOG_ERROR "cannot determine the local address that node2 uses to reach node1 (NODE1_IPV4 empty and no route to ${NODE2_IPV4})"
        exit 1
    fi

    for port in $(seq 18080 18099); do
        if IS_FREE_PORT "${port}"; then
            PEER_PORT="${port}"
            break
        fi
    done
    if [ -z "${PEER_PORT}" ]; then
        LOG_ERROR "no free TCP port in 18080-18099 on node1 for the peer server"
        exit 1
    fi

    printf '%s\n' "${PEER_MARKER}" >"${TEST_DIR}/peer/index.html"
    nohup python3 -m http.server "${PEER_PORT}" --bind 0.0.0.0 --directory "${TEST_DIR}/peer" >"${TEST_DIR}/peer.log" 2>&1 &
    PEER_PID=$!
    LOG_INFO "peer server pid ${PEER_PID} on ${NODE1_ADDR}:${PEER_PORT} (node2 = ${NODE2_IPV4}); remaining budget $(remaining_budget || echo unknown)s"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    LISTENING=0
    for _ in $(seq 1 20); do
        # 同时判"进程还在"和"端口在听"：只判端口会在一端口被别的进程占用时把
        # 我们自己那个起不来的 peer server 当成就绪。
        if kill -0 "${PEER_PID}" 2>/dev/null && ss -ltn 2>/dev/null | grep -q ":${PEER_PORT} "; then
            LISTENING=1
            break
        fi
        sleep 1
    done
    test "${LISTENING}" -eq 1
    CHECK_RESULT $? 0 0 "the peer server on node1 (${NODE1_ADDR}:${PEER_PORT}, pid ${PEER_PID}) never started listening: $(tail -n 5 "${TEST_DIR}/peer.log" | tr '\n' '|')"

    node_cmd "true" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "node2 (${NODE2_IPV4}) does not answer ssh before the reboot"

    code_before=$(node_cmd "curl -sS -m 10 -o /dev/null -w '%{http_code}' http://${NODE1_ADDR}:${PEER_PORT}/")
    body_before=$(node_cmd "curl -sS -m 10 http://${NODE1_ADDR}:${PEER_PORT}/")
    test "${code_before}" = "200" && printf '%s\n' "${body_before}" | grep -q "${PEER_MARKER}"
    CHECK_RESULT $? 0 0 "node2 cannot reach the peer on node1 before the reboot: http_code='${code_before}' body='${body_before}'"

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

    code_after=""
    body_after=""
    for _ in 1 2 3; do
        code_after=$(node_cmd "curl -sS -m 10 -o /dev/null -w '%{http_code}' http://${NODE1_ADDR}:${PEER_PORT}/")
        body_after=$(node_cmd "curl -sS -m 10 http://${NODE1_ADDR}:${PEER_PORT}/")
        test "${code_after}" = "200" && printf '%s\n' "${body_after}" | grep -q "${PEER_MARKER}" && break
        sleep 5
    done
    test "${code_after}" = "200" && test -n "${body_after}" && printf '%s\n' "${body_after}" | grep -q "${PEER_MARKER}"
    CHECK_RESULT $? 0 0 "node2 cannot reach the peer on http://${NODE1_ADDR}:${PEER_PORT}/ after the reboot: http_code='${code_after}' body='${body_after}' (was '${code_before}' before the reboot)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    stop_peer
    rm -rf "${TEST_DIR}"
    DNF_REMOVE "${NODE}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
