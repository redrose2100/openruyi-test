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
# @Desc      :   matrix fs: btrfs_or_vfat badblocks
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_fs_34_btrfs_or_vfat_badblocks"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    matrix_pick_fs_prepare 256M fs34
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    MATRIX_EXPECT_TOOL="badblocks -s -b 4096"; MATRIX_EXPECT_RC=0; MATRIX_EXPECT_BAD=0
    matrix_fs_badblocks
    assert_eq "tool='${MATRIX_TOOL}' rc=${MATRIX_RC} bad_blocks=${MATRIX_BAD_COUNT:-<none>} first='${MATRIX_DETAIL}'" \
        "tool='$(printf '%s' "${MATRIX_EXPECT_TOOL}")' rc=$(printf '%s' "${MATRIX_EXPECT_RC}") bad_blocks=$(printf '%s' "${MATRIX_EXPECT_BAD}")" \
        "a fresh device must scan clean, and filesystems without a block device must be explicitly unsupported"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    matrix_fs_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
