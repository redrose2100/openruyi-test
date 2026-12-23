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
# @Desc      :   matrix quota: xfs over hard write fails
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_quota.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_quota_06_xfs_over_hard_write_fails"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    quota_prepare xfs 512M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    quota_set_user 512 512
    set_rc=$?
    quota_write 2097152 over.bin
    write_rc=$?
    errno_state="missing"
    grep -qi 'Disk quota exceeded' "${TEST_DIR}/write.log" && errno_state="reported"
    size=$(stat -c '%s' "${MATRIX_MNT}/over.bin" 2>/dev/null)
    within="no"
    [ -n "${size}" ] && [ "${size}" -le 524288 ] 2>/dev/null && within="yes"
    state="accepted"
    [ "${write_rc}" -ne 0 ] && state="refused"
    assert_eq "set_rc=${set_rc} write=${state} errno=${errno_state} size=${size:-<none>} bytes_limit=524288 log='$(matrix_evidence "${TEST_DIR}/write.log")'" \
        "set_rc=0 write=refused errno=reported within=yes" \
        "a 2MiB write under an XFS 512KiB hard block quota must fail with EDQUOT and stop at the limit"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    quota_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
