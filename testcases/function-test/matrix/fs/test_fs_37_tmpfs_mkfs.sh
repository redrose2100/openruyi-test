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
# @Desc      :   matrix fs: tmpfs mkfs
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_fs_37_tmpfs_mkfs"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    matrix_fs_prepare tmpfs 32M fs37
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."


    if command -v mkfs.tmpfs >/dev/null 2>&1; then
        mkfs_state="present"
    else
        mkfs_state="absent"
    fi
    matrix_fs_mount_now -o size=16M
    avail=$(df -k --output=avail "${MATRIX_MNT}" 2>/dev/null | tail -n 1 | tr -d ' ')
    avail_state="empty"
    [ -n "${avail}" ] && [ "${avail}" -gt 0 ] 2>/dev/null && avail_state="nonempty"
    assert_eq "mkfs_tmpfs=${mkfs_state} mount_rc=${MATRIX_RC} avail_kb=${avail:-<none>} log='${MATRIX_DETAIL}'" \
        "mkfs_tmpfs=absent mount_rc=0 avail_kb=nonempty" \
        "tmpfs must need no mkfs.tmpfs and mount with usable capacity"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    matrix_fs_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
