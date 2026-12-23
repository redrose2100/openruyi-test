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
# @Desc      :   matrix fs: btrfs_or_vfat quota mount option
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_fs_33_btrfs_or_vfat_quota_mount_option"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    matrix_pick_fs_prepare 256M fs33
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    case "${MATRIX_TYPE}" in vfat) MATRIX_EXPECT_MOUNT=nonzero; MATRIX_EXPECT_OPT=absent ;; *) MATRIX_EXPECT_MOUNT=ok; MATRIX_EXPECT_OPT=present ;; esac
    matrix_fs_quota_mount
    mount_state="ok"
    [ "${MATRIX_RC}" -eq 0 ] || mount_state="nonzero"
    quota_state="absent"
    case "${MATRIX_MOUNT_OPTS}" in
    *quota*) quota_state="present" ;;
    esac
    assert_eq "mount_state=${mount_state} rc=${MATRIX_RC} quota_option=${quota_state} options='${MATRIX_MOUNT_OPTS}' log='${MATRIX_DETAIL}'" \
        "mount_state=$(printf '%s' "${MATRIX_EXPECT_MOUNT}") quota_option=$(printf '%s' "${MATRIX_EXPECT_OPT}")" \
        "quota mount option must be accepted and visible where the filesystem supports it, refused where it does not"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    matrix_fs_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
