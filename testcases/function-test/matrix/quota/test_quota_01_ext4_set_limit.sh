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
# @Desc      :   matrix quota: ext4 set limit
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_quota.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_quota_01_ext4_set_limit"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    quota_prepare ext4 128M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    quota_set_user 512 1024
    set_rc=$?
    quota -u "${QUOTA_USER}" >"${TEST_DIR}/quota.out" 2>&1
    quota_rc=$?
    row=$(grep -m 1 '/' "${TEST_DIR}/quota.out" 2>/dev/null)
    shown=no
    case "${row}" in
    *1024*) shown=yes ;;
    esac
    assert_eq "set_rc=${set_rc} quota_rc=${quota_rc} row='${row:-<none>}' hard_1024_shown=${shown} setlog='$(matrix_evidence "${TEST_DIR}/setquota.log")'" \
        "set_rc=0 quota_rc=0 hard_1024_shown=yes" \
        "setquota must install a 1024 KiB hard block limit that quota(1) reports back"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    quota_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
