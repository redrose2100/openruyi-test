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
# @Desc      :   valgrind detects invalid access, uninitialised use and leaks
# @TC        :   TC-TR-0026-03
# @Upstream  :   testcases/functional/debug/TC-TR-0026-03.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_debug_valgrind"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "valgrind gcc glibc-devel"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    cat >"${TEST_DIR}/valgrind-demo.c" <<'EOF'
#include <stdlib.h>
int main(void) {
    int *p = NULL;
    *p = 1;              /* invalid write */
    int x; if (x) {}      /* uninitialised use */
    int *q = malloc(10); /* leak (not freed) */
    (void)q;
    return 0;
}
EOF
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: valgrind prints its version.
    valgrind --version >"${TEST_DIR}/valgrind-version.log" 2>&1 &&
        grep -qE '^valgrind-[0-9]' "${TEST_DIR}/valgrind-version.log"
    CHECK_RESULT $? 0 0 "valgrind did not print version information."

    # Expected result 2: the source file exists.
    test -f "${TEST_DIR}/valgrind-demo.c"
    CHECK_RESULT $? 0 0 "valgrind-demo.c was not generated."

    # Expected result 3: compile succeeds and the executable is generated.
    (cd "${TEST_DIR}" && gcc -g -o valgrind-demo valgrind-demo.c) && test -x "${TEST_DIR}/valgrind-demo"
    CHECK_RESULT $? 0 0 "gcc -g failed to build valgrind-demo."

    # Expected result 4: all three defects are reported and the exit code is 1.
    (cd "${TEST_DIR}" && valgrind --leak-check=full --error-exitcode=1 ./valgrind-demo) \
        >"${TEST_DIR}/valgrind.log" 2>&1
    valgrind_rc=$?
    test "${valgrind_rc}" -eq 1 &&
        grep -q "Invalid write" "${TEST_DIR}/valgrind.log" &&
        grep -q "Conditional jump or move depends on uninitialised value" "${TEST_DIR}/valgrind.log" &&
        grep -q "definitely lost" "${TEST_DIR}/valgrind.log"
    CHECK_RESULT $? 0 0 "valgrind did not report all defects or returned ${valgrind_rc}: $(grep -E 'Invalid write|Uninitialised|uninitialised|definitely lost|ERROR SUMMARY' "${TEST_DIR}/valgrind.log" | tail -n 10)"

    # Expected result 5: no leftover valgrind-demo or valgrind process.
    leftover_demo=$(proc_pids_by_name valgrind-demo)
    leftover_valgrind=$(proc_pids_by_name valgrind)
    test -z "${leftover_demo}" && test -z "${leftover_valgrind}"
    CHECK_RESULT $? 0 0 "leftover processes found: valgrind-demo='${leftover_demo}' valgrind='${leftover_valgrind}'"

    # Expected result 6: test artifacts are removed.
    rm -f "${TEST_DIR}/valgrind-demo" "${TEST_DIR}/valgrind-demo.c"
    test ! -e "${TEST_DIR}/valgrind-demo" && test ! -e "${TEST_DIR}/valgrind-demo.c"
    CHECK_RESULT $? 0 0 "valgrind test artifacts were not removed."
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
