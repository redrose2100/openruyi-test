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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   matrix signal: SIGSTOP trap caught
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_signal.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_signal_30_stop_trap_caught"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    matrix_require_tools sleep awk cat grep
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    signal_trap_run STOP
    handler_state="present"
    [ -z "${SIG_HANDLER}" ] && handler_state="absent"
    stopped="no"
    [ "${SIG_STATE}" = "T" ] && stopped="yes"
    assert_eq "sig=STOP handler=${handler_state} state=${SIG_STATE:-<none>} stopped=${stopped} detail='${SIG_DETAIL}'" \
        "sig=STOP handler=absent stopped=yes" \
        "SIGSTOP must not be catchable: the trap handler can never run and the process stops"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    signal_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
