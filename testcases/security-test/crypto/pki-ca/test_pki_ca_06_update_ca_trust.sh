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
# @Desc      :   Security test: update-ca-trust is shipped and executable, so trust anchors can be administered
# @TC        :   TC-SEC-PKI-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/pki-ca/pki_ca_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_pki_ca_06_update_ca_trust"

# ca-certificates 提供 /usr/bin/update-ca-trust（trust anchor 管理入口）。
# 判定用 rpm -q --whatprovides（契约：不用 rpm -q 包名，避免 Provides 名假阴性）。
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    pki_require_openssl
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 60 rpm -q --whatprovides /usr/bin/update-ca-trust >"${TEST_DIR}/whatprovides.txt" 2>&1
    wp_rc=$?
    LOG_INFO "rpm -q --whatprovides /usr/bin/update-ca-trust rc=${wp_rc} 输出='$(tr '\n' ' ' <"${TEST_DIR}/whatprovides.txt" | head -c 400)'"

    if [ "${wp_rc}" -ne 0 ] || ! command -v update-ca-trust >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "ca-certificates") || install_rc=$?
        LOG_INFO "DNF_INSTALL ca-certificates rc=${install_rc}"
        timeout 60 rpm -q --whatprovides /usr/bin/update-ca-trust >"${TEST_DIR}/whatprovides.txt" 2>&1
        wp_rc=$?
        LOG_INFO "安装后复测 rpm -q --whatprovides rc=${wp_rc} 输出='$(tr '\n' ' ' <"${TEST_DIR}/whatprovides.txt" | head -c 400)'"
    fi

    # 可用 = 包声明它提供该路径 + 该路径可执行 + 能跑通 --help（不跑 extract，避免改系统信任库）。
    if command -v update-ca-trust >/dev/null 2>&1; then
        timeout 60 update-ca-trust --help >"${TEST_DIR}/help.txt" 2>&1
        help_rc=$?
    else
        help_rc=127
    fi
    LOG_INFO "update-ca-trust --help rc=${help_rc} 输出首行: $(head -n 2 "${TEST_DIR}/help.txt" 2>/dev/null | tr '\n' ' ')"

    result=1
    detail="结论不成立"
    if [ "${wp_rc}" -ne 0 ]; then
        detail="没有包提供 /usr/bin/update-ca-trust"
    elif ! command -v update-ca-trust >/dev/null 2>&1; then
        detail="包声明提供 /usr/bin/update-ca-trust 但命令不可执行"
    elif [ "${help_rc}" -ne 0 ]; then
        detail="update-ca-trust --help 失败 (rc=${help_rc})"
    else
        result=0
        detail="update-ca-trust 可用，由 $(tr '\n' ' ' <"${TEST_DIR}/whatprovides.txt" | head -c 200) 提供"
    fi

    echo "object=update-ca-trust expected=available actual-whatprovides-rc=${wp_rc} actual-help-rc=${help_rc} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 update-ca-trust 可用 (rpm -q --whatprovides /usr/bin/update-ca-trust rc=0 且命令可执行且 --help rc=0), 实测 wp_rc=${wp_rc} help_rc=${help_rc}, 判定='${detail}'; dnf list --available ca-certificates 原文: $(timeout 120 dnf list --available ca-certificates 2>&1 | tr '\n' ' ' | head -c 600)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
