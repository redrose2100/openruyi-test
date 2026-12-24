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
# @Desc   : fs-layer 16: a hard link to a directory is refused with EPERM even for root
# @TC     : TC-FT-FSLAYER-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_16"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_imgfs_up fs16 64M
    mkdir -p "${W5_FS_MNT}/adir"
    printf 'inside\n' >"${W5_FS_MNT}/adir/file.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ln -d "${W5_FS_MNT}/adir" "${W5_FS_MNT}/adir-link" >"${TEST_DIR}/ln.log" 2>&1
    deny_rc=$?
    eperm="no"
    grep -qi 'not permitted' "${TEST_DIR}/ln.log" && eperm="yes"
    link_created="no"
    [ -e "${W5_FS_MNT}/adir-link" ] && link_created="yes"
    ln "${W5_FS_MNT}/adir/file.txt" "${W5_FS_MNT}/file-link" >"${TEST_DIR}/ok.log" 2>&1
    control_rc=$?
    LOG_INFO "dir_link_rc=${deny_rc} eperm=${eperm} link_created=${link_created} file_link_rc=${control_rc} ln_log='$(w5_evidence "${TEST_DIR}/ln.log")'"

    assert_eq "dir_link_rc=${deny_rc} eperm_reported=${eperm} link_created=${link_created} file_link_rc=${control_rc}" \
        "dir_link_rc=1 eperm_reported=yes link_created=no file_link_rc=0" \
        "hard linking a directory must fail with EPERM while hard linking a regular file still works"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
