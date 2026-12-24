#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : net-cc 07: two listeners with SO_REUSEPORT may share one port
# @TC     : TC-FT-NETCC-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_07"
PORT=18081

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools python3
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    python3 "${W5_SOCK}" reuseport 127.0.0.1 "${PORT}" "${TEST_DIR}/ready" 3 >"${TEST_DIR}/srv.log" 2>&1 &
    srv=$!
    W5_PIDS=("${srv}")
    w5_wait_grep 'ready' "${TEST_DIR}/ready" 100
    ready_state=$(head -n 1 "${TEST_DIR}/ready" 2>/dev/null)
    wait "${srv}" >/dev/null 2>&1
    summary=$(tail -n 1 "${TEST_DIR}/srv.log" 2>/dev/null)
    LOG_INFO "port=${PORT} ready_state='${ready_state}' summary='${summary}'"

    assert_eq "both_binds=${ready_state:-<none>} result='${summary:-<none>}'" \
        "both_binds=ready result='sock0=0 sock1=0'" \
        "SO_REUSEPORT must let two sockets listen on 127.0.0.1:${PORT} instead of failing EADDRINUSE"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
