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
    # Each defect gets its own program: a NULL dereference killed the process
    # before the later defects could be reached, so nothing after it was reported.
    cat >"${TEST_DIR}/valgrind-demo.c" <<'EOF'
#include <stdlib.h>
int main(void) {
    char *buf = malloc(4);
    buf[4] = 'x';                    /* invalid write, heap overflow, no crash */
    int *u = malloc(sizeof(int));
    if (*u) { }                      /* uninitialised use */
    free(buf);
    free(u);
    return 0;
}
EOF
    cat >"${TEST_DIR}/leaky.c" <<'EOF'
#include <stdlib.h>
int main(void) {
    void *p = malloc(64);            /* never freed: definitely lost */
    (void)p;
    return 0;
}
EOF
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: valgrind prints its version.
    valgrind --version >"${TEST_DIR}/valgrind-version.log" 2>&1
    valgrind_version_rc=$?
    LOG_INFO "valgrind --version: $(head -n 1 "${TEST_DIR}/valgrind-version.log")"
    test "${valgrind_version_rc}" -eq 0
    CHECK_RESULT $? 0 0 "valgrind --version failed, rc=${valgrind_version_rc}: $(cat "${TEST_DIR}/valgrind-version.log")"

    # Expected result 2: the source fixtures exist (pre_test wrote them; the compile
    # step consumes them). Precondition only, so it is logged.
    test -f "${TEST_DIR}/valgrind-demo.c" && test -f "${TEST_DIR}/leaky.c"
    LOG_INFO "valgrind-demo.c/leaky.c present=$?"

    # Expected result 3: compile succeeds and both executables are generated.
    (cd "${TEST_DIR}" && gcc -g -o valgrind-demo valgrind-demo.c && gcc -g -o leaky leaky.c) &&
        test -x "${TEST_DIR}/valgrind-demo" && test -x "${TEST_DIR}/leaky"
    CHECK_RESULT $? 0 0 "gcc -g failed to build valgrind-demo or leaky."

    # Expected result 4: the two memory errors are reported and the exit code is 1.
    (cd "${TEST_DIR}" && valgrind --leak-check=full --error-exitcode=1 ./valgrind-demo) \
        >"${TEST_DIR}/valgrind.log" 2>&1
    valgrind_rc=$?
    invalid_write_hit=$(grep -c "Invalid write" "${TEST_DIR}/valgrind.log")
    uninit_hit=$(grep -c "uninitialised value" "${TEST_DIR}/valgrind.log")
    LOG_INFO "memcheck hits: invalid_write=${invalid_write_hit} uninitialised=${uninit_hit}"
    # Two separate verdicts: the error exit code (--error-exitcode=1) and that both
    # defect classes were reported. The exact wording is captured for diagnosis only.
    test "${valgrind_rc}" -eq 1 && test "${invalid_write_hit}" -ge 1 && test "${uninit_hit}" -ge 1
    CHECK_RESULT $? 0 0 "valgrind did not report both memory errors or returned ${valgrind_rc}: $(grep -E 'Invalid write|uninitialised|ERROR SUMMARY' "${TEST_DIR}/valgrind.log" | tail -n 10)"

    # Expected result 4b: the known leak is reported and --error-exitcode=99 is honoured.
    (cd "${TEST_DIR}" && valgrind --leak-check=full --error-exitcode=99 ./leaky) >"${TEST_DIR}/vg.log" 2>&1
    vg_rc=$?
    LOG_INFO "leak report: $(grep -m1 'definitely lost' "${TEST_DIR}/vg.log")"
    test "${vg_rc}" -eq 99 && grep -q 'definitely lost' "${TEST_DIR}/vg.log"
    CHECK_RESULT $? 0 0 "valgrind did not report the known leak, rc=${vg_rc}: $(tail -n 20 "${TEST_DIR}/vg.log")"

    # Expected result 5: process names are diagnostic only (proc_pids_by_name also
    # matches other users' valgrind).
    LOG_INFO "process names still present (may belong to other users): valgrind-demo='$(proc_pids_by_name valgrind-demo)' valgrind='$(proc_pids_by_name valgrind)'"

    # Expected result 6: the artifacts exist now and are gone after removal.
    test -x "${TEST_DIR}/valgrind-demo" && test -x "${TEST_DIR}/leaky" &&
        rm -f "${TEST_DIR}/valgrind-demo" "${TEST_DIR}/valgrind-demo.c" "${TEST_DIR}/leaky" "${TEST_DIR}/leaky.c" &&
        test ! -e "${TEST_DIR}/valgrind-demo" && test ! -e "${TEST_DIR}/valgrind-demo.c" &&
        test ! -e "${TEST_DIR}/leaky" && test ! -e "${TEST_DIR}/leaky.c"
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
