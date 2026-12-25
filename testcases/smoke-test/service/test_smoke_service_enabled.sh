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
# @Desc      :   Smoke test: core services are enabled, not just running
# @TC        :   TC-SMOKE-SERVICE-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_service_enabled"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bad=""
    for u in sshd dbus systemd-journald; do
        st=$(systemctl is-enabled "${u}" 2>>"${TEST_DIR}/enabled.err")
        case "${st}" in
        enabled | static | indirect | alias) ;;
        *) bad="${bad}${u}=${st:-<empty>} " ;;
        esac
        printf '%s=%s\n' "${u}" "${st:-<empty>}" >>"${TEST_DIR}/enabled.log"
    done

    test -z "${bad}"
    CHECK_RESULT $? 0 0 "sshd/dbus/systemd-journald 应为 enabled(或 static/indirect), 实际: 异常='${bad}' 读数='$(tr '\n' '|' <"${TEST_DIR}/enabled.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/enabled.err" 2>/dev/null)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
