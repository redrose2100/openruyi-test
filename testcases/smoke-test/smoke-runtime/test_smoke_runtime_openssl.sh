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
# @Desc      :   Smoke test: openssl reports its version and the known SHA-256 of "abc"
# @TC        :   TC-SMOKE-RUNTIME-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_runtime_openssl"
EXPECTED_SHA256="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    openssl version >"${TEST_DIR}/version.log" 2>"${TEST_DIR}/openssl.err"
    version_rc=$?
    printf 'abc' | openssl dgst -sha256 >"${TEST_DIR}/digest.log" 2>>"${TEST_DIR}/openssl.err"
    digest_rc=$?
    digest=$(awk '{print $NF}' "${TEST_DIR}/digest.log")
    version=$(head -n 1 "${TEST_DIR}/version.log")

    test "${version_rc}" -eq 0 && test "${digest_rc}" -eq 0 && printf '%s\n' "${version}" | grep -qE '^OpenSSL [0-9]+\.' && test "${digest}" = "${EXPECTED_SHA256}"
    CHECK_RESULT $? 0 0 "openssl 应报告 OpenSSL 版本且 abc 的 SHA-256 为 ${EXPECTED_SHA256}, 实际: version_rc=${version_rc} digest_rc=${digest_rc} version='${version}' digest='${digest}' stderr='$(cat "${TEST_DIR}/openssl.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
