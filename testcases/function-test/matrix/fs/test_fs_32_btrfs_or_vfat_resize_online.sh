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
# @Desc      :   matrix fs: btrfs_or_vfat resize online
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_fs_32_btrfs_or_vfat_resize_online"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    matrix_pick_fs_prepare 256M fs32
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    case "${MATRIX_TYPE}" in vfat) MATRIX_EXPECT_TOOL=""; MATRIX_EXPECT_RC=127; MATRIX_EXPECT_GROWN=no ;; *) MATRIX_EXPECT_TOOL="btrfs filesystem resize max"; MATRIX_EXPECT_RC=0; MATRIX_EXPECT_GROWN=yes ;; esac
    matrix_fs_mount_now
    mount_rc=${MATRIX_RC}
    if [ -n "${MATRIX_IMG}" ]; then
        cur_size=$(stat -c %s "${MATRIX_IMG}")
        truncate -s $((cur_size * 2)) "${MATRIX_IMG}"
        losetup -c "${MATRIX_DEV}" >"${TEST_DIR}/loopc.log" 2>&1
    fi
    matrix_fs_online_resize
    grown="no"
    [ -n "${MATRIX_BEFORE}" ] && [ -n "${MATRIX_AFTER}" ] && [ "${MATRIX_AFTER}" -gt "${MATRIX_BEFORE}" ] 2>/dev/null && grown="yes"
    assert_eq "mount_rc=${mount_rc} tool='${MATRIX_TOOL}' rc=${MATRIX_RC} before=${MATRIX_BEFORE:-<none>} after=${MATRIX_AFTER:-<none>} grown=${grown} output='${MATRIX_DETAIL}'" \
        "mount_rc=0 tool='$(printf '%s' "${MATRIX_EXPECT_TOOL}")' rc=$(printf '%s' "${MATRIX_EXPECT_RC}") grown=$(printf '%s' "${MATRIX_EXPECT_GROWN}")" \
        "online resize must grow the mounted filesystem (or be explicitly unsupported for this fs)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    matrix_fs_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
