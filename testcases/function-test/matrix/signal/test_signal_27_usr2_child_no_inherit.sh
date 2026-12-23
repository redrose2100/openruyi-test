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
# @Desc      :   matrix signal: SIGUSR2 child no inherit
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_signal.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_signal_27_usr2_child_no_inherit"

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

    signal_child_run USR2
    child_rc="${SIG_RC:-<none>}"
    child_rc_ok="no"
    [ "${child_rc}" = "140" ] && child_rc_ok="yes"
    parent_rc_ok="no"
    [ "${SIG_PARENT_RC}" = "7" ] && parent_rc_ok="yes"
    handler_ok="no"
    [ "${SIG_HANDLER}" = "parent" ] && handler_ok="yes"
    assert_eq "sig=USR2 child_rc=${child_rc} child_default=${child_rc_ok} parent_rc=${SIG_PARENT_RC:-<none>} parent_trap_ran=${handler_ok} parent_clean=${parent_rc_ok}" \
        "sig=USR2 child_default=yes parent_trap_ran=yes parent_clean=yes" \
        "an external child must take the default SIGUSR2 action while the parent's trap still works"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    signal_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
