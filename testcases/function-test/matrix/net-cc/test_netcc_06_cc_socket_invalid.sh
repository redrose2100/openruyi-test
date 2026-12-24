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
# @Desc   : net-cc 06: setsockopt(TCP_CONGESTION) refuses an unknown name with a socket error
# @TC     : TC-FT-NETCC-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_netcc_06"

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

    bad=$(python3 "${W5_SOCK}" cc-set not_a_real_cc 2>&1)
    bad_rc=$(printf '%s' "${bad}" | sed -n 's/.*rc=\([0-9]*\).*/\1/p')
    errno_name=$(printf '%s' "${bad}" | sed -n 's/.*errno=\([A-Za-z0-9]*\).*/\1/p')
    good=$(python3 "${W5_SOCK}" cc-set cubic 2>&1)
    good_rc=$(printf '%s' "${good}" | sed -n 's/.*rc=\([0-9]*\).*/\1/p')
    LOG_INFO "bad='${bad}' good='${good}'"

    assert_eq "bad_setsockopt_rc=${bad_rc:-<none>} errno=${errno_name:-<none>} cubic_setsockopt_rc=${good_rc:-<none>}" \
        "bad_setsockopt_rc=1 errno=ENOENT cubic_setsockopt_rc=0" \
        "an unknown algorithm must make setsockopt fail with ENOENT while cubic is accepted"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
