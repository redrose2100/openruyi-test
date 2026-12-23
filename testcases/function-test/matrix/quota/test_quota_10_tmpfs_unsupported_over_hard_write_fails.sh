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
# @Desc      :   matrix quota: tmpfs unsupported over hard write fails
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_quota.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_quota_10_tmpfs_unsupported_over_hard_write_fails"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    quota_prepare tmpfs 4M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    quota_write 8388608 over.bin
    write_rc=$?
    errno_state="missing"
    grep -qi 'No space left on device' "${TEST_DIR}/write.log" && errno_state="enospc"
    quota_state="absent"
    grep -qi 'Disk quota exceeded' "${TEST_DIR}/write.log" && quota_state="present"
    state="accepted"
    [ "${write_rc}" -ne 0 ] && state="refused"
    assert_eq "write=${state} errno=${errno_state} quota_errno=${quota_state} log='$(matrix_evidence "${TEST_DIR}/write.log")'" \
        "write=refused errno=enospc quota_errno=absent" \
        "tmpfs must fail an 8MiB write with ENOSPC only; there is no quota layer to return EDQUOT"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    quota_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
