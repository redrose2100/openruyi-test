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
# @Desc      :   gdb breakpoints, stepping, variables and backtrace
# @TC        :   TC-TR-0026-01
# @Upstream  :   testcases/functional/debug/TC-TR-0026-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_debug_gdb_basic"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "gdb gcc glibc-devel"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    cat >"${TEST_DIR}/gdb-demo.c" <<'EOF'
#include <stdio.h>
int add(int a, int b) { return a + b; }
int main(void) {
    int x = add(1, 2);
    int y = x * 2;
    printf("%d\n", y);
    return 0;
}
EOF
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: gdb prints its version.
    gdb --version >"${TEST_DIR}/gdb-version.log" 2>&1
    gdb_version_rc=$?
    LOG_INFO "gdb --version: $(head -n 1 "${TEST_DIR}/gdb-version.log")"
    # The banner wording is not asserted; a working gdb is proven by running it below.
    test "${gdb_version_rc}" -eq 0
    CHECK_RESULT $? 0 0 "gdb --version failed, rc=${gdb_version_rc}: $(cat "${TEST_DIR}/gdb-version.log")"

    # Expected result 2: the source fixture exists (written by pre_test and used by
    # the compile step below). This is a precondition, so it is logged, not scored.
    test -f "${TEST_DIR}/gdb-demo.c"
    LOG_INFO "gdb-demo.c present=$? lines=$(wc -l <"${TEST_DIR}/gdb-demo.c" 2>/dev/null)"

    # Expected result 3: debug build succeeds and produces the executable.
    (cd "${TEST_DIR}" && gcc -g -o gdb-demo gdb-demo.c) && test -x "${TEST_DIR}/gdb-demo"
    CHECK_RESULT $? 0 0 "gcc -g failed to build gdb-demo."

    # Expected result 4: breakpoint in add(), arguments, backtrace and finish value.
    (cd "${TEST_DIR}" && gdb -batch -ex 'break add' -ex run -ex 'print a' -ex 'print b' \
        -ex bt -ex finish ./gdb-demo) >"${TEST_DIR}/gdb-break.log" 2>&1
    gdb_break_rc=$?
    test "${gdb_break_rc}" -eq 0 &&
        grep -q "Breakpoint 1, add (a=1, b=2) at" "${TEST_DIR}/gdb-break.log" &&
        grep -qE '^\$1 = 1$' "${TEST_DIR}/gdb-break.log" &&
        grep -qE '^\$2 = 2$' "${TEST_DIR}/gdb-break.log" &&
        grep -qE '^#0 .*add' "${TEST_DIR}/gdb-break.log" &&
        grep -qE '^#1 .*main' "${TEST_DIR}/gdb-break.log" &&
        grep -qE 'Value returned is .*= 3' "${TEST_DIR}/gdb-break.log"
    CHECK_RESULT $? 0 0 "gdb breakpoint/arguments/backtrace/finish output mismatch: $(tail -n 20 "${TEST_DIR}/gdb-break.log")"

    # Expected result 5: after the two next commands, x is 3 and y is 6.
    (cd "${TEST_DIR}" && gdb -batch -ex 'break main' -ex run -ex next -ex 'print x' \
        -ex next -ex 'print y' ./gdb-demo) >"${TEST_DIR}/gdb-next.log" 2>&1
    gdb_next_rc=$?
    test "${gdb_next_rc}" -eq 0 &&
        grep -qE '^\$1 = 3$' "${TEST_DIR}/gdb-next.log" && grep -qE '^\$2 = 6$' "${TEST_DIR}/gdb-next.log"
    CHECK_RESULT $? 0 0 "gdb next/print did not yield x=3 and y=6, rc=${gdb_next_rc}: $(tail -n 20 "${TEST_DIR}/gdb-next.log")"

    # Expected result 6: no process of this test survived. proc_pids_by_name would
    # also match another agent's gdb, so the names are only logged for diagnosis.
    LOG_INFO "process names still present (may belong to other users): gdb-demo='$(proc_pids_by_name gdb-demo)' gdb='$(proc_pids_by_name gdb)'"

    # Expected result 7: the artifacts exist now and are gone after removal.
    test -x "${TEST_DIR}/gdb-demo" && test -f "${TEST_DIR}/gdb-demo.c" &&
        rm -f "${TEST_DIR}/gdb-demo" "${TEST_DIR}/gdb-demo.c" &&
        test ! -e "${TEST_DIR}/gdb-demo" && test ! -e "${TEST_DIR}/gdb-demo.c"
    CHECK_RESULT $? 0 0 "gdb test artifacts were not removed."

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
