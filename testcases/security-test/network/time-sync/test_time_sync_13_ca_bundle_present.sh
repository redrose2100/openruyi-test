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
# @Desc      :   Security test: the ca-certificates package is installed and the system CA bundle is non-empty
# @TC        :   TC-SEC-TSW2-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=150
TEST_DIR="/tmp/sec_time_sync_13_ca_present"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    pkg_ok=1
    timeout 30 rpm -q --whatprovides ca-certificates >/dev/null 2>&1 && pkg_ok=0
    bundle=$(tsw2_ca_bundle)
    size=0
    [ -n "${bundle}" ] && size=$(timeout 10 stat -c '%s' "${bundle}" 2>/dev/null)
    LOG_INFO "ca-certificates 已装=$((1 - pkg_ok)); bundle='${bundle:-<none>}' size=${size:-0}"

    result=1
    if [ "${pkg_ok}" -eq 0 ] && [ -n "${bundle}" ] && [ "${size}" -gt 0 ]; then
        result=0
    fi
    printf 'object=system-ca-bundle expected=pkg-installed,bundle-nonempty actual_pkg=%s actual_bundle=%s size=%s\n' \
        "$((1 - pkg_ok))" "${bundle:-none}" "${size:-0}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 ca-certificates 已安装且系统 CA 包非空, 实测已装=$((1 - pkg_ok)) bundle='${bundle:-<none>}' size='${size:-0}'; dnf list --available ca-certificates 原文: $(timeout 120 dnf list --available ca-certificates 2>&1 | tr '\n' ' ' | head -c 300)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
