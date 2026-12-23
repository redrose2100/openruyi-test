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
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   gcc reports syntax errors without crashing
# @TC        :   TC-TR-0025-02
# @Upstream  :   testcases/functional/toolchain/TC-TR-0025-02.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_toolchain_gcc_syntax"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "gcc glibc-devel"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    cat >"${TEST_DIR}/broken.c" <<'EOF'
#include <stdio.h>

int main(void) {
    int value = ;
    return value;
}
EOF
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    # Expected result 1: non-zero exit code, an error: diagnostic and the location.
    gcc -c "${TEST_DIR}/broken.c" -o "${TEST_DIR}/broken.o" >"${TEST_DIR}/build.log" 2>&1
    build_rc=$?
    # The diagnostic location (file:line:column: error:) is gcc's stable contract and
    # is the test point; the rest of the wording is only logged.
    LOG_INFO "gcc syntax diagnostic: $(grep -m1 'error:' "${TEST_DIR}/build.log")"
    test "${build_rc}" -ne 0 &&
        grep -qE "broken\.c:[0-9]+:[0-9]+: error:" "${TEST_DIR}/build.log"
    CHECK_RESULT $? 0 0 "syntax error was not reported as expected, rc=${build_rc}: $(tail -n 5 "${TEST_DIR}/build.log")"

    # Expected result 2: gcc still prints version information and exits 0.
    gcc --version >"${TEST_DIR}/version.log" 2>&1
    gcc_version_rc=$?
    LOG_INFO "gcc --version: $(head -n 1 "${TEST_DIR}/version.log")"
    test "${gcc_version_rc}" -eq 0
    CHECK_RESULT $? 0 0 "gcc crashed or failed to print version after the syntax error, rc=${gcc_version_rc}."

    # Expected result 3: the broken source file is removed.
    test -f "${TEST_DIR}/broken.c" &&
        rm -f "${TEST_DIR}/broken.c" "${TEST_DIR}/broken.o" "${TEST_DIR}/build.log" "${TEST_DIR}/version.log" &&
        test ! -e "${TEST_DIR}/broken.c"
    CHECK_RESULT $? 0 0 "broken source file was not removed."

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
