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
# @Desc      :   strace records system calls, arguments, return values and signals
# @TC        :   TC-TR-0026-02
# @Upstream  :   testcases/functional/debug/TC-TR-0026-02.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_debug_strace"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "strace gcc glibc-devel"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    cat >"${TEST_DIR}/strace-demo.c" <<'EOF'
#include <stdio.h>
int main(void) {
    FILE *fp = fopen("strace-demo-data", "w");
    if (fp) { fprintf(fp, "hello\n"); fclose(fp); }
    return 0;
}
EOF
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: strace prints its version.
    strace -V >"${TEST_DIR}/strace-version.log" 2>&1 && grep -q "strace" "${TEST_DIR}/strace-version.log"
    CHECK_RESULT $? 0 0 "strace did not print version information."

    # Expected result 2: the source file exists.
    test -f "${TEST_DIR}/strace-demo.c"
    CHECK_RESULT $? 0 0 "strace-demo.c was not generated."

    # Expected result 3: compile succeeds and the executable is generated.
    (cd "${TEST_DIR}" && gcc -o strace-demo strace-demo.c) && test -x "${TEST_DIR}/strace-demo"
    CHECK_RESULT $? 0 0 "gcc failed to build strace-demo."

    # Expected result 4: strace completes with 0 and writes the syscall log.
    (cd "${TEST_DIR}" && strace -f -e trace=openat,read,write -o strace-demo.log ./strace-demo)
    strace_rc=$?
    test "${strace_rc}" -eq 0 && test -s "${TEST_DIR}/strace-demo.log"
    CHECK_RESULT $? 0 0 "strace run failed or produced no log, rc=${strace_rc}"

    # Expected result 5: openat/read/write lines show arguments and return values.
    grep -qE 'openat\(AT_FDCWD, "strace-demo-data", O_WRONLY\|O_CREAT\|O_TRUNC, 0666\) = [0-9]+' "${TEST_DIR}/strace-demo.log" &&
        grep -qE 'write\([0-9]+, "hello\\n", 6\) = 6' "${TEST_DIR}/strace-demo.log" &&
        grep -qE '^read\([0-9]+, .*\) = [0-9]+' "${TEST_DIR}/strace-demo.log"
    CHECK_RESULT $? 0 0 "syscall log misses expected openat/write/read details: $(grep -E 'openat|write' "${TEST_DIR}/strace-demo.log" | tail -n 5)"

    # Expected result 6: strace returns 143 when the tracee is killed by SIGTERM.
    (cd "${TEST_DIR}" && strace -f -o strace-signal.log sh -c 'kill -TERM $$')
    signal_rc=$?
    test "${signal_rc}" -eq 143
    CHECK_RESULT $? 0 0 "strace signal run returned ${signal_rc}, expected 143."

    # Expected result 7: signal log records kill(SIGTERM), SI_USER and killed-by.
    grep -qE 'kill\([0-9]+, SIGTERM\) = 0' "${TEST_DIR}/strace-signal.log" &&
        grep -qE 'si_signo=SIGTERM, si_code=SI_USER' "${TEST_DIR}/strace-signal.log" &&
        grep -qF '+++ killed by SIGTERM +++' "${TEST_DIR}/strace-signal.log"
    CHECK_RESULT $? 0 0 "signal log misses SIGTERM details: $(grep -E 'SIGTERM|kill' "${TEST_DIR}/strace-signal.log" | tail -n 5)"

    # Expected result 8: no leftover tracee or tracer process.
    leftover_demo=$(proc_pids_by_name strace-demo)
    leftover_strace=$(proc_pids_by_name strace)
    test -z "${leftover_demo}" && test -z "${leftover_strace}"
    CHECK_RESULT $? 0 0 "leftover processes found: strace-demo='${leftover_demo}' strace='${leftover_strace}'"

    # Expected result 9: all test artifacts are removed.
    rm -f "${TEST_DIR}/strace-demo" "${TEST_DIR}/strace-demo.c" "${TEST_DIR}/strace-demo-data" \
        "${TEST_DIR}/strace-demo.log" "${TEST_DIR}/strace-signal.log"
    test ! -e "${TEST_DIR}/strace-demo" && test ! -e "${TEST_DIR}/strace-demo.c" &&
        test ! -e "${TEST_DIR}/strace-demo-data" && test ! -e "${TEST_DIR}/strace-demo.log" &&
        test ! -e "${TEST_DIR}/strace-signal.log"
    CHECK_RESULT $? 0 0 "strace test artifacts were not removed."
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
