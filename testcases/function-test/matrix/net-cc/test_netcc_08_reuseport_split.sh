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
# @Desc   : net-cc 08: SO_REUSEPORT spreads 40 connections over both listening sockets
# @TC     : TC-FT-NETCC-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_08"
PORT=18082
CONNS=40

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

    python3 "${W5_SOCK}" reuseport 127.0.0.1 "${PORT}" "${TEST_DIR}/ready" 6 >"${TEST_DIR}/srv.log" 2>&1 &
    srv=$!
    W5_PIDS=("${srv}")
    w5_wait_grep 'ready' "${TEST_DIR}/ready" 100
    ready_state=$(head -n 1 "${TEST_DIR}/ready" 2>/dev/null)
    client=$(python3 "${W5_SOCK}" hammer 127.0.0.1 "${PORT}" "${CONNS}" 2>&1)
    wait "${srv}" >/dev/null 2>&1
    summary=$(tail -n 1 "${TEST_DIR}/srv.log" 2>/dev/null)
    sock0=$(printf '%s' "${summary}" | sed -n 's/sock0=\([0-9]*\).*/\1/p')
    sock1=$(printf '%s' "${summary}" | sed -n 's/sock1=\([0-9]*\).*/\1/p')
    split="no"
    [ -n "${sock0}" ] && [ -n "${sock1}" ] && [ "${sock0}" -ge 1 ] && [ "${sock1}" -ge 1 ] 2>/dev/null && split="yes"
    total="none"
    [ -n "${sock0}" ] && [ -n "${sock1}" ] && total=$((sock0 + sock1)) 2>/dev/null
    LOG_INFO "ready='${ready_state}' client='${client}' summary='${summary}' total=${total}"

    assert_eq "both_binds=${ready_state:-<none>} both_got_connections=${split} total=${total}" \
        "both_binds=ready both_got_connections=yes total=40" \
        "SO_REUSEPORT must load-balance ${CONNS} connections across both listeners, none starved"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
