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
# @Desc   : ns-unshare 16: a +1s monotonic offset in a time namespace is visible only inside
# @TC     : TC-FT-NS-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_ns_16"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools unshare python3
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    w5_require_time_ns
    host_before=$(python3 -c 'import time; print(time.clock_gettime_ns(time.CLOCK_MONOTONIC))' 2>/dev/null)
    inside=$(unshare --time --fork bash -c 'printf "monotonic 1000000000\n" > /proc/self/timens_offsets && python3 -c "import time; print(time.clock_gettime_ns(time.CLOCK_MONOTONIC))"' 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    host_after=$(python3 -c 'import time; print(time.clock_gettime_ns(time.CLOCK_MONOTONIC))' 2>/dev/null)
    if [ -z "${inside}" ] || ! printf '%s' "${inside}" | grep -qE '^[0-9]+$'; then
        LOG_ERROR "Precondition failed: no monotonic timestamp inside the time namespace (inside='${inside}' stderr='$(w5_evidence "${TEST_DIR}/in.err")')"
        exit 1
    fi
    offset_ns=$((inside - host_before))
    shifted="no"
    [ "${offset_ns}" -ge 800000000 ] && [ "${offset_ns}" -le 1600000000 ] && shifted="yes"
    host_delta_ns=$((host_after - host_before))
    host_normal="no"
    [ "${host_delta_ns}" -ge 0 ] && [ "${host_delta_ns}" -le 5000000000 ] && host_normal="yes"
    LOG_INFO "inner_rc=${inner_rc} host_before=${host_before} inside=${inside} offset_ns=${offset_ns} host_delta_ns=${host_delta_ns}"

    assert_eq "inner_rc=${inner_rc} inside_monotonic_shifted_1s=${shifted} host_clock_unshifted=${host_normal}" \
        "inner_rc=0 inside_monotonic_shifted_1s=yes host_clock_unshifted=yes" \
        "the timens monotonic offset must apply inside only; the host monotonic clock must keep running normally"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
