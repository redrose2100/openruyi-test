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
# @Desc      :   matrix fs: btrfs_or_vfat remount ro
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_fs_27_btrfs_or_vfat_remount_ro"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    matrix_pick_fs_prepare 256M fs27
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."


    matrix_fs_mount_now
    mount_rc=${MATRIX_RC}
    mount -o remount,ro "${MATRIX_MNT}" >"${TEST_DIR}/remount.log" 2>&1
    remount_rc=$?
    opts=$(findmnt -rno OPTIONS -T "${MATRIX_MNT}" 2>/dev/null)
    ro_state="rw"
    case ",${opts}," in
    *,ro,*) ro_state="ro" ;;
    esac
    assert_eq "mount_rc=${mount_rc} remount_rc=${remount_rc} ro_state=${ro_state} options='${opts:-<none>}' log='$(matrix_evidence "${TEST_DIR}/remount.log")'" \
        "mount_rc=0 remount_rc=0 ro_state=ro" \
        "mount -o remount,ro must switch the live mount to the ro option"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    matrix_fs_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
