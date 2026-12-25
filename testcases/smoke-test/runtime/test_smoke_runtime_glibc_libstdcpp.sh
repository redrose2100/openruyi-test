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
# @Desc      :   Smoke test: glibc and libstdc++ are reported and consistent
# @TC        :   TC-SMOKE-RUNTIME-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_runtime_glibc_libstdcpp"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ldd --version >"${TEST_DIR}/ldd.log" 2>"${TEST_DIR}/ldd.err"
    ldd_rc=$?
    glibc_ver=$(head -1 "${TEST_DIR}/ldd.log" | awk '{print $NF}')
    libstdcpp=$(ldconfig -p 2>/dev/null | grep -c 'libstdc++.so.6')
    # 二进制兼容的两条底线：glibc 版本可读、C++ 运行时可查。
    test "${ldd_rc}" -eq 0 &&
        printf '%s' "${glibc_ver}" | grep -qE '^[0-9]+\.[0-9]+' &&
        test "${libstdcpp}" -ge 1
    CHECK_RESULT $? 0 0 "glibc 版本应可读且 libstdc++.so.6 应在 ldconfig 缓存中, 实际: ldd_rc=${ldd_rc} glibc='${glibc_ver}' libstdc++_hits=${libstdcpp} ldd_head='$(tr '\n' '|' <"${TEST_DIR}/ldd.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/ldd.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
