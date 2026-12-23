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
# @Desc      :   Security test: pwquality rejects a password shorter than the configured minimum length
# @TC        :   TC-SEC-AP-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_auth_pam_02_pwquality_minlen"
SHORT_PW='Ab3!'
STRONG_PW='SecId-2026-Strong#1'

function install_or_fail() {
    local pkg=$1 bin=$2
    if command -v "${bin}" >/dev/null 2>&1; then
        return 0
    fi
    ( DNF_INSTALL "${pkg}" )
    install_rc=$?
    if command -v "${bin}" >/dev/null 2>&1; then
        return 0
    fi
    LOG_ERROR "前置校验失败: ${bin} 缺失且装 ${pkg} 后仍不可用 (DNF_INSTALL rc=${install_rc}, 期望 command -v ${bin} 非空; dnf list --available ${pkg} 原文: $(timeout 90 dnf list --available "${pkg}" 2>&1 | timeout 10 head -n 5 | timeout 10 tr '\n' ' '))"
    exit 1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    install_or_fail libpwquality pwscore
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '%s\n' "${SHORT_PW}" | timeout 30 pwscore >"${TEST_DIR}/short.out" 2>&1
    short_rc=$?
    printf '%s\n' "${STRONG_PW}" | timeout 30 pwscore >"${TEST_DIR}/strong.out" 2>&1
    strong_rc=$?
    LOG_INFO "pwscore 短口令('${SHORT_PW}') rc=${short_rc} 输出='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/short.out")'"
    LOG_INFO "pwscore 强口令 rc=${strong_rc} 输出='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/strong.out")'"

    # 两个条件缺一不可：短口令必须被拒；强口令必须被接受。
    # 只看"短口令被拒"的话，pwquality 配置坏到拒绝一切口令时也会判绿（负向断言恒真）。
    verdict=0
    [ "${short_rc}" -ne 0 ] || verdict=1
    [ "${strong_rc}" -eq 0 ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=pwquality 最小长度 expected 短口令 '${SHORT_PW}'(4 字符) 被拒 且 强口令被接受 actual 短 rc=${short_rc} 强 rc=${strong_rc}; short='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/short.out")' strong='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/strong.out")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
