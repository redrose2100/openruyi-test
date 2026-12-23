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
# @Desc      :   Security test: pwquality rejects a long all-lowercase password for lacking character classes
# @TC        :   TC-SEC-AP-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_auth_pam_03_pwquality_minclass"
WEAK_PW='abcdefghijkl'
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

    printf '%s\n' "${WEAK_PW}" | timeout 30 pwscore >"${TEST_DIR}/weak.out" 2>&1
    weak_rc=$?
    printf '%s\n' "${STRONG_PW}" | timeout 30 pwscore >"${TEST_DIR}/strong.out" 2>&1
    strong_rc=$?
    LOG_INFO "pwscore 全小写口令('${WEAK_PW}', 12 字符) rc=${weak_rc} 输出='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/weak.out")'"
    LOG_INFO "pwscore 强口令 rc=${strong_rc} 输出='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/strong.out")'"

    # 长度够但只有一个字符类别，必须被拒；强口令必须被接受（正对照，防止"拒绝一切"假绿）。
    verdict=0
    [ "${weak_rc}" -ne 0 ] || verdict=1
    [ "${strong_rc}" -eq 0 ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=pwquality 字符类别/minclass expected 全小写长口令 '${WEAK_PW}' 被拒 且 强口令被接受 actual 弱 rc=${weak_rc} 强 rc=${strong_rc}; weak='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/weak.out")' strong='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/strong.out")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
