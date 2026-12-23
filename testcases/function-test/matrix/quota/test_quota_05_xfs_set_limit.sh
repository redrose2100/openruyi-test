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
# @Desc      :   matrix quota: xfs set limit
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_quota.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_quota_05_xfs_set_limit"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    quota_prepare xfs 512M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    quota_set_user 512 1024
    set_rc=$?
    xfs_quota -x -c "quota -u -h ${QUOTA_USER}" "${MATRIX_MNT}" >"${TEST_DIR}/quota.out" 2>&1
    quota_rc=$?
    shown=no
    grep -q '1024' "${TEST_DIR}/quota.out" && shown=yes
    assert_eq "set_rc=${set_rc} quota_rc=${quota_rc} hard_1024_shown=${shown} report='$(matrix_evidence "${TEST_DIR}/quota.out")' setlog='$(matrix_evidence "${TEST_DIR}/setquota.log")'" \
        "set_rc=0 quota_rc=0 hard_1024_shown=yes" \
        "xfs_quota limit must install a 1024 KiB hard block limit visible in the user quota report"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    quota_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
