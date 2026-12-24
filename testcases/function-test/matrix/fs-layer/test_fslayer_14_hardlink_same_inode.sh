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
# @Desc   : fs-layer 14: a hard link shares the inode and raises the link count to 2
# @TC     : TC-FT-FSLAYER-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_14"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_imgfs_up fs14 64M
    printf 'linked\n' >"${W5_FS_MNT}/orig.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ln "${W5_FS_MNT}/orig.txt" "${W5_FS_MNT}/link.txt" 2>"${TEST_DIR}/ln.err"
    ln_rc=$?
    inode_orig=$(stat -c %i "${W5_FS_MNT}/orig.txt" 2>/dev/null)
    inode_link=$(stat -c %i "${W5_FS_MNT}/link.txt" 2>/dev/null)
    links=$(stat -c %h "${W5_FS_MNT}/orig.txt" 2>/dev/null)
    LOG_INFO "ln_rc=${ln_rc} inode_orig=${inode_orig} inode_link=${inode_link} nlink=${links} ln_err='$(w5_evidence "${TEST_DIR}/ln.err")'"

    assert_eq "ln_rc=${ln_rc} same_inode=$([ -n "${inode_orig}" ] && [ "${inode_orig}" = "${inode_link}" ] && echo yes || echo no) nlink=${links:-<none>}" \
        "ln_rc=0 same_inode=yes nlink=2" \
        "a hard link must point at the same inode and increment st_nlink to 2"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
