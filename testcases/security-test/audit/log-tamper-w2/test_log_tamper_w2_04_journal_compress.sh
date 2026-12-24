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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   Security test: journal compression is not disabled in the effective journald config
# @TC        :   TC-SEC-LTW2-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_log_tamper_w2_04_compress"
CONF="${TEST_DIR}/journald.conf"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ltw2_journald_config "${CONF}"
    compress=$(ltw2_journald_get "${CONF}" "Compress")
    LOG_INFO "生效 Compress='${compress:-<default>}' (空=默认 yes)"

    result=1
    case "${compress}" in
        '' | yes | true | 1) result=0 ;;
        *) LOG_ERROR "Compress 被显式关闭: '${compress}'" ;;
    esac

    printf 'object=journald-compress expected=not-disabled actual=%s\n' \
        "${compress:-default-yes}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 journald 压缩未被关闭 (Compress 为空默认 yes, 或显式 yes), 实测 '${compress:-<default>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
