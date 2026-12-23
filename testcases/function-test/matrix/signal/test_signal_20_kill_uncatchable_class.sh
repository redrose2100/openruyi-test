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
# @Desc      :   matrix signal: SIGKILL uncatchable class
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_signal.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_signal_20_kill_uncatchable_class"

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

    signal_ignore_run KILL
    trap_state="installed"
    [ "${SIG_RC}" = "90" ] && trap_state="rejected"
    [ "${SIG_STATE}" = "gone" ] && trap_state="rejected"
    [ "${SIG_STATE}" = "T" ] && trap_state="rejected"
    assert_eq "sig=KILL trap_install=${trap_state} rc=${SIG_RC:-<none>} state=${SIG_STATE:-<none>} detail='${SIG_DETAIL}'" \
        "sig=KILL trap_install=rejected" \
        "SIGKILL cannot be ignored: trap '' must fail or the signal still kills/stops the process"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    signal_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
