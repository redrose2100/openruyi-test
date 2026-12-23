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
# @Desc      :   matrix quota: ext4 report
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_quota.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_quota_04_ext4_report"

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
    quota_write 262144 report.bin
    write_rc=$?
    sync
    repquota -u "${MATRIX_MNT}" >"${TEST_DIR}/repquota.out" 2>&1
    report_rc=$?
    row=$(awk -v u="${QUOTA_USER}" '$1 == u {print}' "${TEST_DIR}/repquota.out" 2>/dev/null | head -n 1)
    blocks=$(printf '%s\n' "${row}" | awk '{print $2}')
    usage="zero"
    case "${blocks}" in
    '' | 0) usage="zero" ;;
    *[!0-9]*) usage="unknown" ;;
    *) usage="nonzero" ;;
    esac
    assert_eq "set_rc=${set_rc} write_rc=${write_rc} report_rc=${report_rc} usage=${usage} row='${row:-<none>}' log='$(matrix_evidence "${TEST_DIR}/repquota.out")'" \
        "set_rc=0 write_rc=0 report_rc=0 usage=nonzero" \
        "repquota must attribute the written blocks to ${QUOTA_USER}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    quota_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
