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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: at least one of su or sudo can switch identity
# @TC        :   TC-SMOKE-LOG-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_su_or_sudo"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    su_uid=""
    if command -v su >/dev/null 2>&1; then
        su_uid=$(su -s /bin/sh -c 'id -u' nobody 2>"${TEST_DIR}/su.err" | tr -d '[:space:]')
        su_rc=$?
    else
        echo "su not packaged" >"${TEST_DIR}/su.err"
        su_rc=127
    fi

    sudo_uid=""
    if command -v sudo >/dev/null 2>&1; then
        sudo_uid=$(sudo -n id -u 2>"${TEST_DIR}/sudo.err" | tr -d '[:space:]')
        sudo_rc=$?
    else
        echo "sudo not packaged" >"${TEST_DIR}/sudo.err"
        sudo_rc=127
    fi

    elevated=1
    if [ "${su_rc}" -eq 0 ] && [ "${su_uid}" != "0" ] && [ -n "${su_uid}" ]; then
        elevated=0
    fi
    if [ "${sudo_rc}" -eq 0 ] && [ "${sudo_uid}" = "0" ]; then
        elevated=0
    fi

    test "${elevated}" -eq 0
    CHECK_RESULT $? 0 0 "su 或 sudo 应能切换身份, 实际: su_rc=${su_rc} su_uid='${su_uid}' su_err='$(cat "${TEST_DIR}/su.err")' sudo_rc=${sudo_rc} sudo_uid='${sudo_uid}' sudo_err='$(cat "${TEST_DIR}/sudo.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
