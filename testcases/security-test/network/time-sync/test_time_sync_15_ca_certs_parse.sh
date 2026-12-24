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
# @Desc      :   Security test: every certificate in the system CA bundle parses with openssl (no corrupt trust anchors)
# @TC        :   TC-SEC-TSW2-15
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_time_sync_15_ca_parse"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}/certs"
    tsw2_require_openssl
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bundle=$(tsw2_ca_bundle)
    if [ -z "${bundle}" ]; then
        LOG_ERROR "前置缺失: 系统 CA 包不存在或为空"
        exit 1
    fi
    count=$(tsw2_split_certs "${bundle}" "${TEST_DIR}/certs" | tail -n 1)
    bad=0
    detail=""
    for cert in "${TEST_DIR}"/certs/cert-*.pem; do
        [ -f "${cert}" ] || continue
        if ! timeout 20 openssl x509 -noout -in "${cert}" >/dev/null 2>"${cert}.err"; then
            bad=$((bad + 1))
            detail="${detail}${cert##*/}:$(head -n 1 "${cert}.err" | tr ' ' '_' | head -c 120) "
        fi
    done
    LOG_INFO "CA 包 ${bundle}: 拆出 ${count} 张, 解析失败 ${bad} 张: ${detail:-<none>}"

    result=1
    if [ "${count}" -ge 1 ] && [ "${bad}" -eq 0 ]; then
        result=0
    fi
    printf 'object=ca-bundle-parse expected=all-parse,certs>=1 actual_certs=%s bad=%s\n' \
        "${count}" "${bad}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望系统 CA 包中每张证书都能被 openssl 解析, 实测 ${count} 张中失败 ${bad} 张: ${detail:-<none>}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
