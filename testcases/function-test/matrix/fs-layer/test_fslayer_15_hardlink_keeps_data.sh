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
# @Desc   : fs-layer 15: after unlinking one hard link the other name still returns the data
# @TC     : TC-FT-FSLAYER-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_15"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_imgfs_up fs15 64M
    printf 'payload\n' >"${W5_FS_MNT}/first.txt"
    ln "${W5_FS_MNT}/first.txt" "${W5_FS_MNT}/second.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'appended\n' >>"${W5_FS_MNT}/first.txt"
    rm -f "${W5_FS_MNT}/first.txt"
    first_gone="no"
    [ -e "${W5_FS_MNT}/first.txt" ] || first_gone="yes"
    remaining=$(cat "${W5_FS_MNT}/second.txt" 2>"${TEST_DIR}/read.err" | tr '\n' ',')
    read_rc=$?
    nlink=$(stat -c %h "${W5_FS_MNT}/second.txt" 2>/dev/null)
    LOG_INFO "first_gone=${first_gone} second_content='${remaining}' nlink=${nlink:-<none>} read_err='$(w5_evidence "${TEST_DIR}/read.err")'"

    assert_eq "first_gone=${first_gone} second_content='${remaining}' nlink=${nlink:-<none>}" \
        "first_gone=yes second_content='payload,appended,' nlink=1" \
        "unlinking one name must not lose the shared data; the surviving link keeps both writes"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
