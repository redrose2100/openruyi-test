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
# @Desc   : fs-layer 02: writing through the merged mount copies the file up and leaves lowerdir intact
# @TC     : TC-FT-FSLAYER-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_02"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_ovl_up fs02 64M
    printf 'original\n' >"${W5_LOWER}/copied.txt"
    w5_ovl_mount
    if [ "${W5_OVL_RC}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: overlay mount failed rc=${W5_OVL_RC} output='$(w5_evidence "${TEST_DIR}/ovl.log")'"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'rewritten\n' >"${W5_MERGE}/copied.txt" 2>"${TEST_DIR}/write.err"
    write_rc=$?
    merged_content=$(cat "${W5_MERGE}/copied.txt" 2>/dev/null)
    lower_content=$(cat "${W5_LOWER}/copied.txt" 2>/dev/null)
    upper_content=$(cat "${W5_UPPER}/copied.txt" 2>/dev/null)
    LOG_INFO "write_rc=${write_rc} merged='${merged_content}' lower='${lower_content}' upper='${upper_content}' write_err='$(w5_evidence "${TEST_DIR}/write.err")'"

    assert_eq "write_rc=${write_rc} merged='${merged_content}' upper='${upper_content:-<absent>}' lower='${lower_content}'" \
        "write_rc=0 merged='rewritten' upper='rewritten' lower='original'" \
        "a write through the merge must copy up to upperdir and must not modify the lowerdir file"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
