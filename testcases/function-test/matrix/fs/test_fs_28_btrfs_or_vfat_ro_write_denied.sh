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
# @Desc      :   matrix fs: btrfs_or_vfat ro write denied
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_fs_28_btrfs_or_vfat_ro_write_denied"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    matrix_pick_fs_prepare 256M fs28
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."


    matrix_fs_mount_now
    mount_rc=${MATRIX_RC}
    printf 'precious\n' >"${MATRIX_MNT}/keep.txt" 2>/dev/null
    before=$(md5sum "${MATRIX_MNT}/keep.txt" 2>/dev/null | awk '{print $1}')
    mount -o remount,ro "${MATRIX_MNT}" >/dev/null 2>&1
    printf 'must-not-land\n' >"${MATRIX_MNT}/blocked.txt" 2>"${TEST_DIR}/write.err"
    write_rc=$?
    blocked="absent"
    [ -e "${MATRIX_MNT}/blocked.txt" ] && blocked="present"
    errno_state="missing"
    grep -qi 'read-only file system' "${TEST_DIR}/write.err" && errno_state="reported"
    after=$(md5sum "${MATRIX_MNT}/keep.txt" 2>/dev/null | awk '{print $1}')
    data_state="intact"
    [ "${before}" = "${after}" ] && [ -n "${before}" ] || data_state="changed"
    assert_eq "mount_rc=${mount_rc} write_rc=${write_rc} blocked=${blocked} errno=${errno_state} data=${data_state} err='$(matrix_evidence "${TEST_DIR}/write.err")'" \
        "mount_rc=0 write_rc=nonzero blocked=absent errno=reported data=intact" \
        "a write on a read-only mount must fail with EROFS, create no file, and leave data intact"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    matrix_fs_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
