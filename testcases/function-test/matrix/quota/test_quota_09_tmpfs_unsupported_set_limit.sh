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
# @Desc      :   matrix quota: tmpfs unsupported set limit
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_quota.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_quota_09_tmpfs_unsupported_set_limit"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    quota_prepare tmpfs 4M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    quotaon -u "${MATRIX_MNT}" >"${TEST_DIR}/quotaon.log" 2>&1
    quotaon_rc=$?
    setquota -u "${QUOTA_USER}" 512 1024 0 0 "${MATRIX_MNT}" >"${TEST_DIR}/setquota.log" 2>&1
    set_rc=$?
    state="unexpectedly-supported"
    [ "${quotaon_rc}" -ne 0 ] && [ "${set_rc}" -ne 0 ] && state="explicitly-unsupported"
    assert_eq "quotaon_rc=${quotaon_rc} setquota_rc=${set_rc} state=${state} quotaon='$(matrix_evidence "${TEST_DIR}/quotaon.log")' setquota='$(matrix_evidence "${TEST_DIR}/setquota.log")'" \
        "state=explicitly-unsupported" \
        "tmpfs has no quota support: quotaon/setquota must refuse it instead of pretending to set a limit"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    quota_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
