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
# @Desc   : fs-layer 01: a lowerdir file is visible and readable through the merged mount
# @TC     : TC-FT-FSLAYER-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_01"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_ovl_up fs01 64M
    printf 'lower-data\n' >"${W5_LOWER}/shared.txt"
    w5_ovl_mount
    if [ "${W5_OVL_RC}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: overlay mount failed rc=${W5_OVL_RC} output='$(w5_evidence "${TEST_DIR}/ovl.log")'"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    merged_content=$(cat "${W5_MERGE}/shared.txt" 2>"${TEST_DIR}/read.err")
    read_rc=$?
    upper_copy="present"
    [ -f "${W5_UPPER}/shared.txt" ] || upper_copy="absent"
    LOG_INFO "merged_content='${merged_content}' read_rc=${read_rc} upper_copy=${upper_copy} read_err='$(w5_evidence "${TEST_DIR}/read.err")'"

    assert_eq "content='${merged_content}' read_rc=${read_rc} upper_has_file=${upper_copy}" \
        "content='lower-data' read_rc=0 upper_has_file=absent" \
        "reading through the merged mount must return the lowerdir content without copying it up"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
