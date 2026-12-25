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
# @Desc      :   Smoke test: repo GPG signing keys are imported into the rpm database
# @TC        :   TC-SMOKE-PKG-14
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_pkg_gpg_keys"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpm -q gpg-pubkey >"${TEST_DIR}/keys.log" 2>"${TEST_DIR}/keys.err"
    keys_rc=$?
    key_count=$(grep -c '^gpg-pubkey-' "${TEST_DIR}/keys.log")
    gpgcheck=$(grep -rhE '^[[:space:]]*gpgcheck' /etc/dnf/dnf.conf /etc/yum.repos.d/*.repo 2>/dev/null | grep -c '1')

    test "${keys_rc}" -eq 0 && test "${key_count}" -ge 1
    CHECK_RESULT $? 0 0 "rpm 库中应至少有 1 个 gpg-pubkey(仓库签名公钥), 实际: rc=${keys_rc} keys=${key_count} gpgcheck_enabled_lines=${gpgcheck} output='$(tr '\n' '|' <"${TEST_DIR}/keys.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/keys.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
