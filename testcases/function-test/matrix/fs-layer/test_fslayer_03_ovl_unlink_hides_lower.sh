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
# @Desc   : fs-layer 03: removing a lowerdir file through the merge hides it while lowerdir keeps it
# @TC     : TC-FT-FSLAYER-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_03"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_ovl_up fs03 64M
    printf 'keep\n' >"${W5_LOWER}/gone.txt"
    w5_ovl_mount
    if [ "${W5_OVL_RC}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: overlay mount failed rc=${W5_OVL_RC} output='$(w5_evidence "${TEST_DIR}/ovl.log")'"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    visible_before="no"
    [ -f "${W5_MERGE}/gone.txt" ] && visible_before="yes"
    rm -f "${W5_MERGE}/gone.txt" 2>"${TEST_DIR}/rm.err"
    rm_rc=$?
    visible_after="no"
    [ -e "${W5_MERGE}/gone.txt" ] && visible_after="yes"
    lower_still="no"
    [ -f "${W5_LOWER}/gone.txt" ] && lower_still="yes"
    LOG_INFO "visible_before=${visible_before} rm_rc=${rm_rc} visible_after=${visible_after} lower_still_present=${lower_still} rm_err='$(w5_evidence "${TEST_DIR}/rm.err")'"

    assert_eq "visible_before=${visible_before} visible_after=${visible_after} lower_present=${lower_still}" \
        "visible_before=yes visible_after=no lower_present=yes" \
        "unlinking through the merge must hide the file in the merge only (whiteout), lowerdir stays intact"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
