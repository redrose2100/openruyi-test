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
# @Desc      :   gcc compiles, links and runs a simple C program
# @TC        :   TC-TR-0025-01
# @Upstream  :   testcases/functional/toolchain/TC-TR-0025-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_toolchain_gcc_build"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "gcc glibc-devel"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    cat >"${TEST_DIR}/sum.c" <<'EOF'
#include <stdio.h>

int main(void) {
    int sum = 1 + 2;
    printf("%d\n", sum);
    return 0;
}
EOF
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    # Expected result 1: gcc prints version information and exits 0. The banner words
    # are logged; a working toolchain is proven by the compile below.
    gcc --version >"${TEST_DIR}/version.log" 2>&1
    gcc_version_rc=$?
    LOG_INFO "gcc --version: $(head -n 1 "${TEST_DIR}/version.log")"
    test "${gcc_version_rc}" -eq 0
    CHECK_RESULT $? 0 0 "gcc --version failed, rc=${gcc_version_rc}: $(cat "${TEST_DIR}/version.log")"

    # Expected result 2: compile and link succeeds and the executable is generated.
    (cd "${TEST_DIR}" && gcc -o sum_bin sum.c) && test -x "${TEST_DIR}/sum_bin"
    CHECK_RESULT $? 0 0 "gcc failed to build the test program."

    # Expected result 3: the program prints 3 and exits 0.
    program_output=$("${TEST_DIR}/sum_bin")
    program_rc=$?
    test "${program_rc}" -eq 0 && test "${program_output}" = "3"
    CHECK_RESULT $? 0 0 "test program output/exit code mismatch, rc=${program_rc} output=${program_output}"

    # Expected result 4: source file and executable are removed.
    test -f "${TEST_DIR}/sum.c" && test -x "${TEST_DIR}/sum_bin" &&
        rm -f "${TEST_DIR}/sum.c" "${TEST_DIR}/sum_bin" &&
        test ! -e "${TEST_DIR}/sum.c" && test ! -e "${TEST_DIR}/sum_bin"
    CHECK_RESULT $? 0 0 "test source/executable were not removed."

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
