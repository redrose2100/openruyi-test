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
    strace -V >"${TEST_DIR}/strace-version.log" 2>&1
    strace_version_rc=$?
    LOG_INFO "strace -V: $(head -n 1 "${TEST_DIR}/strace-version.log")"
    test "${strace_version_rc}" -eq 0
    CHECK_RESULT $? 0 0 "strace -V failed, rc=${strace_version_rc}: $(cat "${TEST_DIR}/strace-version.log")"

    # Expected result 2: the source fixture exists (pre_test wrote it; the compile
    # step below consumes it). Precondition only, so it is logged.
    test -f "${TEST_DIR}/strace-demo.c"
    LOG_INFO "strace-demo.c present=$?"

    # Expected result 3: compile succeeds and the executable is generated.
    (cd "${TEST_DIR}" && gcc -o strace-demo strace-demo.c) && test -x "${TEST_DIR}/strace-demo"
    CHECK_RESULT $? 0 0 "gcc failed to build strace-demo."

    # Expected result 4: strace completes with 0 and writes the syscall log.
    (cd "${TEST_DIR}" && strace -f -e trace=openat,read,write -o strace-demo.log ./strace-demo)
    strace_rc=$?
    test "${strace_rc}" -eq 0 && test -s "${TEST_DIR}/strace-demo.log"
    CHECK_RESULT $? 0 0 "strace run failed or produced no log, rc=${strace_rc}"

    # Expected result 5: openat/write/read lines show arguments and return values.
    grep -qE 'openat\(AT_FDCWD, "strace-demo-data", O_WRONLY.*O_CREAT.*O_TRUNC.*\) = [0-9]+' "${TEST_DIR}/strace-demo.log" &&
        grep -qE 'write\([0-9]+, "hello\\n", 6\)[[:space:]]+=[[:space:]]+6' "${TEST_DIR}/strace-demo.log" &&
        grep -qE '^[0-9]+[[:space:]]+read\([0-9]+, .*\)[[:space:]]+=[[:space:]]+[0-9]+' "${TEST_DIR}/strace-demo.log"
    CHECK_RESULT $? 0 0 "syscall log misses expected openat/write/read details: $(grep -E 'openat|write|read' "${TEST_DIR}/strace-demo.log" | tail -n 5)"

    # Expected result 5b: tracing a fixed call sequence records the file access.
    strace -f -e trace=%file,write,read -o "${TEST_DIR}/strace-file.log" \
        sh -c 'cat /etc/hostname >/dev/null' >/dev/null 2>&1
    grep -Eq 'openat\(AT_FDCWD,[[:space:]]+"/etc/hostname"' "${TEST_DIR}/strace-file.log"
    CHECK_RESULT $? 0 0 "strace did not record the openat of /etc/hostname: $(head -n 5 "${TEST_DIR}/strace-file.log")"

    # Expected result 6/7: the signal trace records SIGTERM for a child that is not
    # exec'd; a shell that execs its own killer leaves no separate SIGTERM line.
    sh -c 'strace -f -e trace=signal -o "${1}/strace-signal.log" sh -c "sleep 30 & kill -TERM \$!"' _ "${TEST_DIR}" >/dev/null 2>&1
    # The outer sh masks strace's status, so the log itself has to exist first.
    test -s "${TEST_DIR}/strace-signal.log"
    signal_log_rc=$?
    LOG_INFO "strace-signal.log bytes=$(stat -c '%s' "${TEST_DIR}/strace-signal.log" 2>/dev/null || echo absent)"
    LOG_INFO "SIGTERM hits=$(grep -c 'SIGTERM' "${TEST_DIR}/strace-signal.log" 2>/dev/null || echo 0)"
    LOG_INFO "kill-ish lines: $(grep -nE 'kill|tgkill|tkill' "${TEST_DIR}/strace-signal.log" 2>/dev/null | head -20 | tr '\n' '|')"
    test "${signal_log_rc}" -eq 0 &&
        grep -qE 'kill\([0-9]+, SIGTERM\)[[:space:]]+=[[:space:]]+0' "${TEST_DIR}/strace-signal.log" &&
        grep -qF 'killed by SIGTERM' "${TEST_DIR}/strace-signal.log"
    CHECK_RESULT $? 0 0 "strace did not record SIGTERM: $(head -n 5 "${TEST_DIR}/strace-signal.log")"

    # Expected result 8: process names are diagnostic only; proc_pids_by_name also
    # matches other agents' processes, so it cannot be a verdict about this case.
    LOG_INFO "process names still present (may belong to other users): strace-demo='$(proc_pids_by_name strace-demo)' strace='$(proc_pids_by_name strace)'"

    # Expected result 9: the artifacts exist now and are gone after removal.
    test -x "${TEST_DIR}/strace-demo" && test -f "${TEST_DIR}/strace-demo.c" &&
        test -f "${TEST_DIR}/strace-demo-data" && test -s "${TEST_DIR}/strace-demo.log" &&
        rm -f "${TEST_DIR}/strace-demo" "${TEST_DIR}/strace-demo.c" "${TEST_DIR}/strace-demo-data" \
            "${TEST_DIR}/strace-demo.log" "${TEST_DIR}/strace-file.log" "${TEST_DIR}/strace-signal.log" &&
        test ! -e "${TEST_DIR}/strace-demo" && test ! -e "${TEST_DIR}/strace-demo.c" &&
        test ! -e "${TEST_DIR}/strace-demo-data" && test ! -e "${TEST_DIR}/strace-demo.log"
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
