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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: id/whoami report a consistent numeric uid and user name
# @TC        :   TC-SMOKE-CMD-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_id_whoami"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    id -u >"${TEST_DIR}/uid.log" 2>"${TEST_DIR}/id.err"
    uid_rc=$?
    uid=$(tr -d '\r\n' <"${TEST_DIR}/uid.log")
    id -un >"${TEST_DIR}/uname.log" 2>>"${TEST_DIR}/id.err"
    uname_rc=$?
    uname_out=$(tr -d '\r\n' <"${TEST_DIR}/uname.log")
    whoami >"${TEST_DIR}/whoami.log" 2>>"${TEST_DIR}/id.err"
    whoami_rc=$?
    whoami_out=$(tr -d '\r\n' <"${TEST_DIR}/whoami.log")

    test "${uid_rc}" -eq 0 && test "${uname_rc}" -eq 0 && test "${whoami_rc}" -eq 0 &&
        printf '%s' "${uid}" | grep -qE '^[0-9]+$' &&
        test -n "${uname_out}" && test "${uname_out}" = "${whoami_out}"
    CHECK_RESULT $? 0 0 "id -u 应为数字, id -un 应与 whoami 一致, 实际: uid_rc=${uid_rc} uid='${uid}' uname_rc=${uname_rc} name='${uname_out}' whoami_rc=${whoami_rc} whoami='${whoami_out}' stderr='$(tr '\n' '|' <"${TEST_DIR}/id.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
