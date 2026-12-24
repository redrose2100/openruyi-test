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
# @Desc   : time-clock 05: clock_settime(CLOCK_REALTIME) moves realtime by the requested step
# @TC     : TC-FT-CLOCK-05

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_clock_05"
STEP=30

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools python3 date systemctl
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_time_stop_sync
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before_s=$(date +%s)
    jump_line=$(w5_clock_run jump "${STEP}")
    jump_rc=$(w5_clock_get "${jump_line}" rc)
    after_s=$(date +%s)
    advanced=$((after_s - before_s))
    exact="no"
    [ "${advanced}" -ge "${STEP}" ] && [ "${advanced}" -le $((STEP + 3)) ] && exact="yes"
    LOG_INFO "jump_rc=${jump_rc} before=${before_s} after=${after_s} advanced=${advanced} jump_line='${jump_line}'"

    assert_eq "jump_rc=${jump_rc} applied_step=${exact}" \
        "jump_rc=0 applied_step=yes" \
        "clock_settime(+${STEP}s) must be observable by date(1) with the same step (no silent clamp)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_time_restore_sync
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
