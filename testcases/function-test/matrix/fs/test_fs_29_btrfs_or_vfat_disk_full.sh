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
# @Desc      :   matrix fs: btrfs_or_vfat disk full
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_fs_29_btrfs_or_vfat_disk_full"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    matrix_pick_fs_prepare 128M fs29
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."


    matrix_fs_mount_now
    mount_rc=${MATRIX_RC}
    printf 'precious\n' >"${MATRIX_MNT}/keep.txt" 2>/dev/null
    before=$(md5sum "${MATRIX_MNT}/keep.txt" 2>/dev/null | awk '{print $1}')
    dd if=/dev/zero of="${MATRIX_MNT}/fill.bin" bs=1M count=512 >"${TEST_DIR}/dd.log" 2>&1
    dd_rc=$?
    errno_state="missing"
    grep -q 'No space left on device' "${TEST_DIR}/dd.log" && errno_state="reported"
    after=$(md5sum "${MATRIX_MNT}/keep.txt" 2>/dev/null | awk '{print $1}')
    data_state="intact"
    [ "${before}" = "${after}" ] && [ -n "${before}" ] || data_state="changed"
    usage=$(df -h --output=pcent "${MATRIX_MNT}" 2>/dev/null | tail -n 1 | tr -d ' ')
    assert_eq "mount_rc=${mount_rc} dd_rc=${dd_rc} errno=${errno_state} data=${data_state} usage=${usage:-<none>} log='$(matrix_evidence "${TEST_DIR}/dd.log")'" \
        "mount_rc=0 dd_rc=nonzero errno=reported data=intact usage=100%" \
        "filling the filesystem must end with ENOSPC and leave existing data readable"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    matrix_fs_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
