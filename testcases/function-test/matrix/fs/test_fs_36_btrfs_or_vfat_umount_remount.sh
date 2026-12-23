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
# @Desc      :   matrix fs: btrfs_or_vfat umount remount
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_fs_36_btrfs_or_vfat_umount_remount"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    matrix_pick_fs_prepare 256M fs36
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."


    matrix_fs_mount_now
    mount_rc=${MATRIX_RC}
    printf 'cycle-payload\n' >"${MATRIX_MNT}/payload.txt" 2>/dev/null
    before=$(md5sum "${MATRIX_MNT}/payload.txt" 2>/dev/null | awk '{print $1}')
    umount "${MATRIX_MNT}" >"${TEST_DIR}/umount.log" 2>&1
    umount_rc=$?
    mount -t "${MATRIX_TYPE}" "${MATRIX_DEV}" "${MATRIX_MNT}" >"${TEST_DIR}/mount2.log" 2>&1
    remount_rc=$?
    after=$(md5sum "${MATRIX_MNT}/payload.txt" 2>/dev/null | awk '{print $1}')
    data_state="intact"
    if [ -z "${before}" ] || [ "${before}" != "${after}" ]; then
        data_state="lost"
    fi
    assert_eq "mount_rc=${mount_rc} umount_rc=${umount_rc} remount_rc=${remount_rc} data=${data_state} before=${before:-<none>} after=${after:-<none>} log='$(matrix_evidence "${TEST_DIR}/mount2.log")'" \
        "mount_rc=0 umount_rc=0 remount_rc=0 data=intact" \
        "payload must survive an unmount/remount cycle byte-for-byte"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    matrix_fs_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
