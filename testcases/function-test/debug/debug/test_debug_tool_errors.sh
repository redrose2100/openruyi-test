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
# @Desc      :   gdb/strace/valgrind diagnostics on permission and bad input
# @TC        :   TC-TR-0026-04
# @Upstream  :   testcases/functional/debug/TC-TR-0026-04.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_debug_tool_errors"
TEST_USER="openruyi"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "gdb strace valgrind"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    chmod 777 "${TEST_DIR}"
    if [ "$(id -u)" -ne 0 ]; then
        LOG_WARN "skip: this case must run as root to switch to ${TEST_USER}; current uid=$(id -u)"
        exit 255
    fi
    if ! id -u "${TEST_USER}" >/dev/null 2>&1; then
        LOG_WARN "skip: non-root user ${TEST_USER} does not exist"
        exit 255
    fi
    if ! command -v runuser >/dev/null 2>&1; then
        LOG_WARN "skip: runuser is not available to execute commands as ${TEST_USER}"
        exit 255
    fi
    cap_hex=$(grep -i '^CapEff' /proc/self/status | awk '{print $2}')
    user_cap_hex=$(runuser -u "${TEST_USER}" -- env PATH=/usr/bin:/usr/sbin:/bin:/sbin grep -i '^CapEff' /proc/self/status | awk '{print $2}')
    if [ -z "${user_cap_hex}" ]; then
        LOG_WARN "skip: cannot read CapEff of ${TEST_USER}"
        exit 255
    fi
    if [ $((16#${user_cap_hex})) -ne 0 ] && [ $((16#${user_cap_hex} & 16#80000)) -ne 0 ]; then
        LOG_WARN "skip: ${TEST_USER} has CAP_SYS_PTRACE set (CapEff=${user_cap_hex}), ptrace is not restricted"
        exit 255
    fi
    LOG_INFO "root CapEff=${cap_hex}, ${TEST_USER} CapEff=${user_cap_hex}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    run_as_user() { runuser -u "${TEST_USER}" -- env PATH=/usr/bin:/usr/sbin:/bin:/sbin "$@"; }

    # Expected result 1: CAP_SYS_PTRACE (0x80000) is not set for the test user.
    user_cap_hex=$(run_as_user grep -i '^CapEff' /proc/self/status | awk '{print $2}')
    test -n "${user_cap_hex}" && test $((16#${user_cap_hex} & 16#80000)) -eq 0
    CHECK_RESULT $? 0 0 "CapEff of ${TEST_USER} has CAP_SYS_PTRACE set: ${user_cap_hex}"

    # Expected result 2: the three tools are visible to the restricted user and run
    # /bin/true successfully. A tool that is simply not on that PATH is reported as
    # such, not as a permission problem.
    missing=$(runuser -u "${TEST_USER}" -- env PATH=/usr/bin:/usr/sbin:/bin:/sbin sh -c 'for c in gdb strace valgrind; do command -v "$c" >/dev/null 2>&1 || echo "$c"; done')
    test -z "${missing}"
    CHECK_RESULT $? 0 0 "tools not visible in the restricted user's PATH: ${missing}"

    run_as_user gdb -batch -ex run /bin/true >"${TEST_DIR}/gdb-true.log" 2>&1
    gdb_true_rc=$?
    run_as_user strace -o /dev/null /bin/true >"${TEST_DIR}/strace-true.log" 2>&1
    strace_true_rc=$?
    run_as_user valgrind --error-exitcode=1 /bin/true >"${TEST_DIR}/valgrind-true.log" 2>&1
    valgrind_true_rc=$?
    test "${gdb_true_rc}" -eq 0 && test "${strace_true_rc}" -eq 0 && test "${valgrind_true_rc}" -eq 0
    CHECK_RESULT $? 0 0 "positive control failed: gdb=${gdb_true_rc} strace=${strace_true_rc} valgrind=${valgrind_true_rc}"

    # Expected result 3: ptrace works for root and is denied to the restricted user.
    # The root attach is the positive control: without it a denial proves nothing.
    sleep 60 &
    ptrace_target=$!
    timeout 30 gdb -batch -ex detach -p "${ptrace_target}" >"${TEST_DIR}/gdb-attach-root.log" 2>&1
    gdb_attach_root_rc=$?
    test "${gdb_attach_root_rc}" -eq 0
    CHECK_RESULT $? 0 0 "root cannot attach to its own process, a denial below would be meaningless: rc=${gdb_attach_root_rc}: $(tail -n 3 "${TEST_DIR}/gdb-attach-root.log")"

    run_as_user timeout 30 gdb -batch -p "${ptrace_target}" >"${TEST_DIR}/gdb-attach.log" 2>&1
    gdb_attach_rc=$?
    run_as_user timeout 30 strace -p "${ptrace_target}" >"${TEST_DIR}/strace-attach.log" 2>&1
    strace_attach_rc=$?
    if [ "${gdb_attach_rc}" -eq 127 ] || [ "${strace_attach_rc}" -eq 127 ]; then
        # rc=127 means the tool was not visible to the restricted user at all: that is an
        # environment problem, not a ptrace denial, so it has to be recorded as a failure.
        # Both rc values stay in the message so it is clear which tool was missing.
        worst_rc=${gdb_attach_rc}
        [ "${strace_attach_rc}" -eq 127 ] && worst_rc=127
        CHECK_RESULT "${worst_rc}" 127 1 "tool not visible to ${TEST_USER} (rc=127), this is not a ptrace denial: gdb_attach_rc=${gdb_attach_rc} strace_attach_rc=${strace_attach_rc}" 1
    else
        test "${gdb_attach_rc}" -ne 0 && test "${strace_attach_rc}" -ne 0 &&
            grep -qiE "Operation not permitted|Permission denied" "${TEST_DIR}/gdb-attach.log" &&
            grep -qiE "Operation not permitted|Permission denied" "${TEST_DIR}/strace-attach.log"
        CHECK_RESULT $? 0 0 "PTRACE denial mismatch: gdb rc=${gdb_attach_rc} strace rc=${strace_attach_rc}: $(tail -n 3 "${TEST_DIR}/gdb-attach.log" "${TEST_DIR}/strace-attach.log")"
    fi
    kill "${ptrace_target}" 2>/dev/null
    wait "${ptrace_target}" 2>/dev/null

    # Expected result 4: gdb reports a missing target and exits 1.
    run_as_user gdb -batch ./no-such-file >"${TEST_DIR}/gdb-missing.log" 2>&1
    gdb_missing_rc=$?
    test "${gdb_missing_rc}" -eq 1 && grep -q "No such file or directory" "${TEST_DIR}/gdb-missing.log"
    CHECK_RESULT $? 0 0 "gdb missing-file behavior mismatch, rc=${gdb_missing_rc}: $(cat "${TEST_DIR}/gdb-missing.log")"

    # Expected result 5: strace reports a missing target and exits 1.
    run_as_user strace ./no-such-file >"${TEST_DIR}/strace-missing.log" 2>&1
    strace_missing_rc=$?
    test "${strace_missing_rc}" -eq 1 && grep -q "Cannot stat" "${TEST_DIR}/strace-missing.log"
    CHECK_RESULT $? 0 0 "strace missing-file behavior mismatch, rc=${strace_missing_rc}: $(cat "${TEST_DIR}/strace-missing.log")"

    # Expected result 6: valgrind reports a missing target and exits 127.
    run_as_user valgrind ./no-such-file >"${TEST_DIR}/valgrind-missing.log" 2>&1
    valgrind_missing_rc=$?
    test "${valgrind_missing_rc}" -eq 127 && grep -q "No such file or directory" "${TEST_DIR}/valgrind-missing.log"
    CHECK_RESULT $? 0 0 "valgrind missing-file behavior mismatch, rc=${valgrind_missing_rc}: $(cat "${TEST_DIR}/valgrind-missing.log")"

    # Expected result 7: gdb rejects an undefined command and exits 1.
    run_as_user gdb -batch -ex 'nosuchcommand' /bin/true >"${TEST_DIR}/gdb-badcmd.log" 2>&1
    gdb_badcmd_rc=$?
    test "${gdb_badcmd_rc}" -eq 1 && grep -q "Undefined command" "${TEST_DIR}/gdb-badcmd.log"
    CHECK_RESULT $? 0 0 "gdb bad-command behavior mismatch, rc=${gdb_badcmd_rc}: $(cat "${TEST_DIR}/gdb-badcmd.log")"

    # Expected result 8: strace rejects an invalid syscall filter and exits 1.
    run_as_user strace -e trace=nosuchsyscall /bin/true >"${TEST_DIR}/strace-badsys.log" 2>&1
    strace_badsys_rc=$?
    test "${strace_badsys_rc}" -eq 1 && grep -q "invalid system call" "${TEST_DIR}/strace-badsys.log"
    CHECK_RESULT $? 0 0 "strace invalid-syscall behavior mismatch, rc=${strace_badsys_rc}: $(cat "${TEST_DIR}/strace-badsys.log")"

    # Expected result 9: valgrind rejects an unknown tool and exits 1.
    run_as_user valgrind --tool=nosuchtool /bin/true >"${TEST_DIR}/valgrind-badtool.log" 2>&1
    valgrind_badtool_rc=$?
    test "${valgrind_badtool_rc}" -eq 1 && grep -q "failed to start tool" "${TEST_DIR}/valgrind-badtool.log"
    CHECK_RESULT $? 0 0 "valgrind unknown-tool behavior mismatch, rc=${valgrind_badtool_rc}: $(cat "${TEST_DIR}/valgrind-badtool.log")"

    # Expected result 10: no residual tools, no segfault and no new core dump.
    leftover="$(proc_pids_by_name gdb)$(proc_pids_by_name strace)$(proc_pids_by_name valgrind)"
    core_count=$(find /var/lib/systemd/coredump /var/crash -maxdepth 1 -type f -newermt '-15 minutes' 2>/dev/null | wc -l)
    segfault_hits=$(grep -ril "Segmentation fault" "${TEST_DIR}" | wc -l)
    test -z "${leftover}" && test "${core_count}" -eq 0 && test "${segfault_hits}" -eq 0
    CHECK_RESULT $? 0 0 "residual process='${leftover}', new core dumps=${core_count}, segfault logs=${segfault_hits}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
