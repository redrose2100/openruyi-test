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
# @Desc      :   Security test: the system CA bundle contains certificates only, never private key material
# @TC        :   TC-SEC-TSW2-20
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_time_sync_20_ca_privkey"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bundle=$(tsw2_ca_bundle)
    if [ -z "${bundle}" ]; then
        LOG_ERROR "前置缺失: 系统 CA 包不存在或为空"
        exit 1
    fi
    certs=$(timeout 30 grep -c 'BEGIN CERTIFICATE' "${bundle}" 2>/dev/null || true)
    privkeys=$(timeout 30 grep -c 'PRIVATE KEY' "${bundle}" 2>/dev/null || true)
    LOG_INFO "${bundle}: CERTIFICATE=${certs} PRIVATE KEY=${privkeys}"

    result=1
    if [ "${certs}" -ge 1 ] && [ "${privkeys}" -eq 0 ]; then
        result=0
    fi
    printf 'object=ca-bundle-private-key expected=certs-only actual_certs=%s actual_privkeys=%s\n' \
        "${certs}" "${privkeys}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望系统 CA 包只含证书、绝不含私钥, 实测 CERTIFICATE=${certs} PRIVATE KEY=${privkeys}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
