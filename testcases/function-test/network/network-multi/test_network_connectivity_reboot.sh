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
# @Desc      :   DNS resolution and HTTP reachability on node 2 across a reboot
# @TC        :   TC-TR-0010-01
# @Upstream  :   testcases/functional/network/TC-TR-0010-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# node 1 runs this case and makes every assertion; node 2 is rebooted in between.
# The public name is the measured object of this case (the owner allows internet
# access for the behaviour under test).
EXECUTE_T=20m
TEST_DIR="/tmp/oe_test_network_connectivity"
NODE=2
TARGET_HOST="www.example.com"
TARGET_URL="http://www.example.com/"
EXPECT_CODE=200

function node_cmd() {
    P_SSH_CMD --node "${NODE}" --cmd "$1"
}

function node_boot_id() {
    node_cmd "cat /proc/sys/kernel/random/boot_id"
}

function node_resolve() {
    node_cmd "getent hosts ${TARGET_HOST}"
}

function node_http_code() {
    node_cmd "curl -sS -L -m 10 -o /dev/null -w '%{http_code}' ${TARGET_URL}"
}

# 用例剩余预算（秒）。mugen.sh 由用例声明的时长归一后导出绝对 deadline；直接执行脚本时
# 没有该变量，返回 1 表示"没有预算信息"。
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
# 按墙钟判超时：旧的"waited += 2 计数"在 node2 不可达时每轮要花 30s 建连超时，
# 同一参数最坏会等 30 倍，足以把用例顶到外层 deadline。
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
# 到 node2 的路由，那会把"从没重启"误判成"已下电"（调用前已在 reboot 前证明 ssh 可用）。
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

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ -z "${NODE2_IPV4:-}" ]; then
        LOG_ERROR "missing 2-machine environment: NODE2_IPV4 is empty, TC-TR-0010-01 needs node2 as the rebooted client."
        exit 255
    fi
    DNF_INSTALL "curl" 2
    LOG_INFO "node2 is ${NODE2_IPV4}; remaining budget $(remaining_budget || echo unknown)s"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    node_cmd "true" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "node2 (${NODE2_IPV4}) does not answer ssh before the connectivity baseline"

    resolved_before=$(node_resolve)
    test -n "${resolved_before}"
    CHECK_RESULT $? 0 0 "node2 cannot resolve ${TARGET_HOST} before the reboot: getent returned nothing"
    LOG_INFO "node2 resolves ${TARGET_HOST} to [$(printf '%s' "${resolved_before}" | tr '\n' ' ')] before the reboot"

    code_before=$(node_http_code)
    test "${code_before}" = "${EXPECT_CODE}"
    CHECK_RESULT $? 0 0 "node2 cannot reach ${TARGET_URL} before the reboot: http_code='${code_before}', expected ${EXPECT_CODE}"

    boot_id_before=$(node_boot_id)
    test -n "${boot_id_before}"
    CHECK_RESULT $? 0 0 "node2 returned no boot id before the reboot"

    node_cmd "reboot" >"${TEST_DIR}/reboot.log" 2>&1
    reboot_rc=$?
    LOG_INFO "reboot rc=${reboot_rc} (non-zero is normal when the connection drops): $(tail -n 3 "${TEST_DIR}/reboot.log" | tr '\n' '|')"
    sleep 5
    # 每一步等待都按剩余预算夹紧：三条等待串起来可能超过用例声明的时长，用例会被外层
    # SIGTERM 杀掉，失败原因就被记成"超时"而不是"node2 没重启/没回来"。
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

    resolved_after=$(node_resolve)
    test -n "${resolved_after}"
    CHECK_RESULT $? 0 0 "node2 cannot resolve ${TARGET_HOST} after the reboot: getent returned nothing (pre-reboot answer was [$(printf '%s' "${resolved_before}" | tr '\n' ' ')])"
    LOG_INFO "node2 resolves ${TARGET_HOST} to [$(printf '%s' "${resolved_after}" | tr '\n' ' ')] after the reboot"

    code_after=""
    for _ in 1 2 3; do
        code_after=$(node_http_code)
        test "${code_after}" = "${EXPECT_CODE}" && break
        sleep 5
    done
    test "${code_after}" = "${EXPECT_CODE}"
    CHECK_RESULT $? 0 0 "node2 cannot reach ${TARGET_URL} after the reboot: http_code='${code_after}', expected ${EXPECT_CODE} (was '${code_before}' before the reboot)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE "${NODE}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
