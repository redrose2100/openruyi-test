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
# @Desc      :   matrix quota: ext4 soft limit grace
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_quota.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_quota_03_ext4_soft_limit_grace"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    quota_prepare ext4 128M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    quota_set_user 512 2048
    set_rc=$?
    quota_write 1048576 soft.bin
    write_rc=$?
    quota -u -s "${QUOTA_USER}" >"${TEST_DIR}/quota-s.out" 2>&1
    grace_rc=$?
    grace_state="absent"
    grep -Eq '([0-9]+days|expires)' "${TEST_DIR}/quota-s.out" && grace_state="listed"
    assert_eq "set_rc=${set_rc} write_rc=${write_rc} grace_rc=${grace_rc} grace=${grace_state} report='$(matrix_evidence "${TEST_DIR}/quota-s.out")'" \
        "set_rc=0 write_rc=0 grace=listed" \
        "a 1MiB write over the 512KiB soft limit but under the 2MiB hard limit must succeed and show a grace entry"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    quota_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
