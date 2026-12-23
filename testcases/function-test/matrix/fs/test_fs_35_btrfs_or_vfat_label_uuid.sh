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
# @Desc      :   matrix fs: btrfs_or_vfat label uuid
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_fs_35_btrfs_or_vfat_label_uuid"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    matrix_pick_fs_prepare 256M fs35
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    case "${MATRIX_TYPE}" in vfat) MATRIX_EXPECT_TOOL="fatlabel" ;; *) MATRIX_EXPECT_TOOL="btrfs filesystem label" ;; esac; MATRIX_EXPECT_RC=0; MATRIX_EXPECT_LABEL=yes; MATRIX_EXPECT_UUID=present
    matrix_fs_label_uuid "matrixfs11"
    label_ok="no"
    [ "${MATRIX_LABEL_READBACK}" = "matrixfs11" ] && label_ok="yes"
    uuid_state="absent"
    [ -n "${MATRIX_UUID}" ] && uuid_state="present"
    assert_eq "tool='${MATRIX_TOOL}' rc=${MATRIX_RC} label='${MATRIX_LABEL_READBACK}' uuid='${MATRIX_UUID}' label_ok=${label_ok} uuid_state=${uuid_state} log='${MATRIX_DETAIL}'" \
        "tool='$(printf '%s' "${MATRIX_EXPECT_TOOL}")' rc=$(printf '%s' "${MATRIX_EXPECT_RC}") label_ok=$(printf '%s' "${MATRIX_EXPECT_LABEL}") uuid_state=$(printf '%s' "${MATRIX_EXPECT_UUID}")" \
        "label write/readback and UUID reporting must match the filesystem's real capability"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    matrix_fs_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
