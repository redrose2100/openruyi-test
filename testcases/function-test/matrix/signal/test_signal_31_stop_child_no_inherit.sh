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
# @Desc      :   matrix signal: SIGSTOP child no inherit
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_signal.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_signal_31_stop_child_no_inherit"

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

    signal_child_run STOP
    child_stopped="no"
    [ "${SIG_CHILD_STATE}" = "T" ] && child_stopped="yes"
    parent_alive="no"
    [ "${SIG_PARENT_STATE}" != "gone" ] && [ -n "${SIG_PARENT_STATE}" ] && parent_alive="yes"
    handler_state="present"
    [ -z "${SIG_HANDLER}" ] && handler_state="absent"
    assert_eq "sig=STOP child_state=${SIG_CHILD_STATE:-<none>} parent_state=${SIG_PARENT_STATE:-<none>} child_stopped=${child_stopped} parent_alive=${parent_alive} parent_handler=${handler_state}" \
        "sig=STOP child_stopped=yes parent_alive=yes parent_handler=absent" \
        "an external child does not inherit the parent's SIGSTOP trap: it stops while the parent survives"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    signal_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
