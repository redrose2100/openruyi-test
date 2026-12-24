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
# @Desc   : sched-oom 16: without CAP_SYS_NICE a normal user cannot take SCHED_FIFO
# @TC     : TC-FT-SCHED-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_sched_16"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools chrt setpriv
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    setpriv --reuid=nobody --regid=nogroup --clear-groups chrt -f 10 sleep 5 >"${TEST_DIR}/deny.log" 2>&1
    deny_rc=$?
    setpriv --reuid=nobody --regid=nogroup --clear-groups chrt -o 0 sleep 5 >"${TEST_DIR}/allow.log" 2>&1
    allow_rc=$?
    eperm="no"
    grep -qi 'not permitted' "${TEST_DIR}/deny.log" && eperm="yes"
    LOG_INFO "fifo_rc=${deny_rc} other_rc=${allow_rc} deny_log='$(w5_evidence "${TEST_DIR}/deny.log")'"

    assert_eq "fifo_as_nobody_rc=${deny_rc} eperm_reported=${eperm} other_as_nobody_rc=${allow_rc}" \
        "fifo_as_nobody_rc=1 eperm_reported=yes other_as_nobody_rc=0" \
        "SCHED_FIFO must be refused with EPERM for a normal user while SCHED_OTHER is allowed"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
