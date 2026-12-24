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
# @Desc   : fs-layer 06: a file created through the merge lands in upperdir only
# @TC     : TC-FT-FSLAYER-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_06"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_ovl_up fs06 64M
    w5_ovl_mount
    if [ "${W5_OVL_RC}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: overlay mount failed rc=${W5_OVL_RC} output='$(w5_evidence "${TEST_DIR}/ovl.log")'"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'fresh\n' >"${W5_MERGE}/fresh.txt" 2>"${TEST_DIR}/write.err"
    write_rc=$?
    in_upper="no"
    [ -f "${W5_UPPER}/fresh.txt" ] && in_upper="yes"
    in_lower="yes"
    [ -e "${W5_LOWER}/fresh.txt" ] || in_lower="no"
    merged_content=$(cat "${W5_MERGE}/fresh.txt" 2>/dev/null)
    LOG_INFO "write_rc=${write_rc} in_upper=${in_upper} in_lower=${in_lower} merged='${merged_content}' write_err='$(w5_evidence "${TEST_DIR}/write.err")'"

    assert_eq "write_rc=${write_rc} upper_has_file=${in_upper} lower_has_file=${in_lower} merged='${merged_content}'" \
        "write_rc=0 upper_has_file=yes lower_has_file=no merged='fresh'" \
        "a new file written through the merge must exist in upperdir and never in the lowerdir"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
