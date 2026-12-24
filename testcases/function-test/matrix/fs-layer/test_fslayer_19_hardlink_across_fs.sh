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
# @Desc   : fs-layer 19: a hard link across two filesystems is refused with EXDEV
# @TC     : TC-FT-FSLAYER-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_19"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_imgfs_up fs19 64M
    printf 'cross\n' >"${W5_FS_MNT}/cross.txt"
    W5_OTHER="${TEST_DIR}/other"
    mkdir -p "${W5_OTHER}"
    mount -t tmpfs -o size=1M tmpfs "${W5_OTHER}" >"${TEST_DIR}/tmpfs.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "Precondition failed: mount -t tmpfs on ${W5_OTHER} failed: $(w5_evidence "${TEST_DIR}/tmpfs.log")"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ln -f "${W5_FS_MNT}/cross.txt" "${W5_OTHER}/cross-link" >"${TEST_DIR}/cross.log" 2>&1
    cross_rc=$?
    exdev="no"
    grep -qi 'cross-device' "${TEST_DIR}/cross.log" && exdev="yes"
    ln -f "${W5_FS_MNT}/cross.txt" "${W5_FS_MNT}/same-link" >"${TEST_DIR}/same.log" 2>&1
    same_rc=$?
    LOG_INFO "cross_rc=${cross_rc} exdev=${exdev} same_fs_rc=${same_rc} cross_log='$(w5_evidence "${TEST_DIR}/cross.log")'"

    assert_eq "cross_fs_rc=${cross_rc} exdev_reported=${exdev} same_fs_rc=${same_rc}" \
        "cross_fs_rc=1 exdev_reported=yes same_fs_rc=0" \
        "link(2) across two mounted filesystems must fail with EXDEV while the same-fs link succeeds"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if mountpoint -q "${W5_OTHER:-/nonexistent}" 2>/dev/null; then
        umount -f "${W5_OTHER}" >/dev/null 2>&1 || umount -l "${W5_OTHER}" >/dev/null 2>&1
    fi
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
