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
# @Desc      :   matrix fs: btrfs_or_vfat mount
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_fs_26_btrfs_or_vfat_mount"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    matrix_pick_fs_prepare 256M fs26
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."


    matrix_fs_mount_now
    target=$(findmnt -rno TARGET "${MATRIX_MNT}" 2>/dev/null)
    fstype=$(findmnt -rno FSTYPE "${MATRIX_MNT}" 2>/dev/null)
    printf 'mounted-by-matrix\n' >"${MATRIX_MNT}/probe.txt" 2>"${TEST_DIR}/probe.err"
    probe_rc=$?
    probe=$(cat "${MATRIX_MNT}/probe.txt" 2>/dev/null)
    assert_eq "mount_rc=${MATRIX_RC} target=${target:-<none>} type=${fstype:-<none>} probe_rc=${probe_rc} probe='${probe:-<none>}' err='$(matrix_evidence "${TEST_DIR}/probe.err")'" \
        "mount_rc=0 target=${MATRIX_MNT} type=$(printf '%s' "${MATRIX_TYPE}") probe_rc=0 probe=mounted-by-matrix" \
        "mount must attach the filesystem at ${MATRIX_MNT} and the mountpoint must be writable"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    matrix_fs_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
