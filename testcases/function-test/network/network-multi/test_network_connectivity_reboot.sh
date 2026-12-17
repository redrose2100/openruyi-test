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

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ -z "${NODE2_IPV4:-}" ]; then
        LOG_ERROR "missing 2-machine environment: NODE2_IPV4 is empty, TC-TR-0010-01 needs node2 as the rebooted client."
        exit 255
    fi
    DNF_INSTALL "curl" 2
    LOG_INFO "node2 is ${NODE2_IPV4}"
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
    sleep 5
    wait_node_down 300
    down_rc=$?
    REMOTE_REBOOT_WAIT "${NODE}" 600
    wait_rc=$?
    test "${down_rc}" -eq 0 && test "${wait_rc}" -eq 0
    CHECK_RESULT $? 0 0 "node2 never went down or never came back after the reboot: down_rc=${down_rc} wait_rc=${wait_rc}"

    boot_id_after=$(wait_boot_id_change "${boot_id_before}" 120)
    CHECK_RESULT $? 0 0 "node2 boot id did not change (still '${boot_id_before}'), the reboot command did not take effect"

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
