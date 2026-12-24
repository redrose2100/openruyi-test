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
# @Desc   : net-cc 09: SO_REUSEADDR alone still refuses a second listener on the same port
# @TC     : TC-FT-NETCC-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_09"
PORT=18083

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

    summary=$(python3 "${W5_SOCK}" reuseaddr-twice 127.0.0.1 "${PORT}" 2>&1)
    first_rc=$(printf '%s' "${summary}" | sed -n 's/.*first_rc=\([0-9]*\).*/\1/p')
    second_rc=$(printf '%s' "${summary}" | sed -n 's/.*second_rc=\([0-9]*\).*/\1/p')
    errno_name=$(printf '%s' "${summary}" | sed -n 's/.*errno=\([A-Za-z0-9]*\).*/\1/p')
    LOG_INFO "port=${PORT} summary='${summary}'"

    assert_eq "first_rc=${first_rc:-<none>} second_rc=${second_rc:-<none>} errno=${errno_name:-<none>}" \
        "first_rc=0 second_rc=1 errno=EADDRINUSE" \
        "SO_REUSEADDR must not allow a second listener on a port that is already listening"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
