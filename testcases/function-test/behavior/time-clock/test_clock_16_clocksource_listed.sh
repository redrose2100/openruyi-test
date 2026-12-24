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
# @Desc   : time-clock 16: the active clocksource is listed in the available set
# @TC     : TC-FT-CLOCK-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_16"
CS_DIR="/sys/devices/system/clocksource/clocksource0"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    current=$(cat "${CS_DIR}/current_clocksource" 2>"${TEST_DIR}/cur.err" | tr -d '[:space:]')
    available=$(cat "${CS_DIR}/available_clocksource" 2>"${TEST_DIR}/avail.err" | tr -d '\n')
    if [ -z "${current}" ] || [ -z "${available}" ]; then
        LOG_ERROR "Precondition failed: cannot read clocksource sysfs (current='${current}' available='${available}')"
        exit 1
    fi
    listed="no"
    for candidate in ${available}; do
        [ "${candidate}" = "${current}" ] && listed="yes"
    done
    LOG_INFO "current='${current}' available='${available}' listed=${listed}"

    assert_eq "current_nonempty=$([ -n "${current}" ] && echo yes || echo no) current_in_available=${listed}" \
        "current_nonempty=yes current_in_available=yes" \
        "the clocksource in use must be one of the sources the kernel advertises as available"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
