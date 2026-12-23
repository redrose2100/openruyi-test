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
        # A non-root runner cannot switch to the restricted account at all; there is
        # no third outcome, so this is a failure of the run rather than a skip.
        LOG_ERROR "this case must run as root to switch to ${TEST_USER}; current uid=$(id -u)"
        exit 1
    fi
    if ! id -u "${TEST_USER}" >/dev/null 2>&1; then
        # openruyi is the image's default user; its absence is a product defect.
        LOG_ERROR "the default user ${TEST_USER} does not exist"
        exit 1
    fi
    if ! command -v runuser >/dev/null 2>&1; then
        LOG_ERROR "runuser is not available to execute commands as ${TEST_USER}"
        exit 1
    fi
    cap_hex=$(grep -i '^CapEff' /proc/self/status | awk '{print $2}')
    user_cap_hex=$(runuser -u "${TEST_USER}" -- env PATH=/usr/bin:/usr/sbin:/bin:/sbin grep -i '^CapEff' /proc/self/status | awk '{print $2}')
    if [ -z "${user_cap_hex}" ]; then
        LOG_ERROR "cannot read CapEff of ${TEST_USER}"
        exit 1
    fi
    if [ $((16#${user_cap_hex} & 16#80000)) -ne 0 ]; then
        # A normal user carrying CAP_SYS_PTRACE is exactly the privilege
        # misconfiguration this case exists to catch, so it must be red.
        LOG_ERROR "${TEST_USER} has CAP_SYS_PTRACE set (CapEff=${user_cap_hex}); ptrace is not restricted, this is the failure being tested"
        exit 1
    fi
    LOG_INFO "root CapEff=${cap_hex}, ${TEST_USER} CapEff=${user_cap_hex}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    run_as_user() { runuser -u "${TEST_USER}" -- env PATH=/usr/bin:/usr/sbin:/bin:/sbin "$@"; }
    # Timestamp for the "no new core dump" check below; find -newermt is relative to
    # this instant so an older dump in the image is not counted.
    run_started=$(date '+%F %T')

    # Positive control: the restricted-user launcher itself works. Without it every
    # non-zero exit below could be "runuser failed" rather than a tool behaviour.
    run_as_user true >"${TEST_DIR}/launcher.log" 2>&1
    launcher_rc=$?
    test "${launcher_rc}" -eq 0
    CHECK_RESULT $? 0 0 "cannot execute commands as ${TEST_USER}: rc=${launcher_rc}: $(cat "${TEST_DIR}/launcher.log")"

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
        # The verdict is "both tools failed to attach"; the kernel wording is
        # recorded for diagnosis, not asserted (locale/kernel version dependent).
        LOG_INFO "ptrace denial text: gdb='$(grep -miE 'operation not permitted|permission denied' "${TEST_DIR}/gdb-attach.log" | head -n 1)' strace='$(grep -miE 'operation not permitted|permission denied' "${TEST_DIR}/strace-attach.log" | head -n 1)'"
        test "${gdb_attach_rc}" -ne 0 && test "${strace_attach_rc}" -ne 0
        CHECK_RESULT $? 0 0 "PTRACE denial mismatch: gdb rc=${gdb_attach_rc} strace rc=${strace_attach_rc}: $(tail -n 3 "${TEST_DIR}/gdb-attach.log" "${TEST_DIR}/strace-attach.log")"
    fi
    kill "${ptrace_target}" 2>/dev/null
    wait "${ptrace_target}" 2>/dev/null

    # Expected result 4: gdb reports a missing target and exits 1.
    # Each "bad input" verdict is "non-zero exit and a diagnostic was printed". The
    # exact exit code (gdb 1, valgrind 127, ...) and the English wording are
    # version-specific, so they are recorded instead of asserted.
    run_as_user gdb -batch ./no-such-file >"${TEST_DIR}/gdb-missing.log" 2>&1
    gdb_missing_rc=$?
    LOG_INFO "gdb missing-file diagnostic: $(head -n 1 "${TEST_DIR}/gdb-missing.log")"
    test "${gdb_missing_rc}" -ne 0 && test -s "${TEST_DIR}/gdb-missing.log"
    CHECK_RESULT $? 0 0 "gdb missing-file behavior mismatch, rc=${gdb_missing_rc}: $(cat "${TEST_DIR}/gdb-missing.log")"

    # Expected result 5: strace reports a missing target and fails.
    run_as_user strace ./no-such-file >"${TEST_DIR}/strace-missing.log" 2>&1
    strace_missing_rc=$?
    LOG_INFO "strace missing-file diagnostic: $(head -n 1 "${TEST_DIR}/strace-missing.log")"
    test "${strace_missing_rc}" -ne 0 && test -s "${TEST_DIR}/strace-missing.log"
    CHECK_RESULT $? 0 0 "strace missing-file behavior mismatch, rc=${strace_missing_rc}: $(cat "${TEST_DIR}/strace-missing.log")"

    # Expected result 6: valgrind reports a missing target and fails.
    run_as_user valgrind ./no-such-file >"${TEST_DIR}/valgrind-missing.log" 2>&1
    valgrind_missing_rc=$?
    LOG_INFO "valgrind missing-file diagnostic: $(head -n 1 "${TEST_DIR}/valgrind-missing.log")"
    test "${valgrind_missing_rc}" -ne 0 && test -s "${TEST_DIR}/valgrind-missing.log"
    CHECK_RESULT $? 0 0 "valgrind missing-file behavior mismatch, rc=${valgrind_missing_rc}: $(cat "${TEST_DIR}/valgrind-missing.log")"

    # Expected result 7: gdb rejects an undefined command.
    run_as_user gdb -batch -ex 'nosuchcommand' /bin/true >"${TEST_DIR}/gdb-badcmd.log" 2>&1
    gdb_badcmd_rc=$?
    LOG_INFO "gdb bad-command diagnostic: $(head -n 1 "${TEST_DIR}/gdb-badcmd.log")"
    test "${gdb_badcmd_rc}" -ne 0 && test -s "${TEST_DIR}/gdb-badcmd.log"
    CHECK_RESULT $? 0 0 "gdb bad-command behavior mismatch, rc=${gdb_badcmd_rc}: $(cat "${TEST_DIR}/gdb-badcmd.log")"

    # Expected result 8: strace rejects an invalid syscall filter.
    run_as_user strace -e trace=nosuchsyscall /bin/true >"${TEST_DIR}/strace-badsys.log" 2>&1
    strace_badsys_rc=$?
    LOG_INFO "strace invalid-syscall diagnostic: $(head -n 1 "${TEST_DIR}/strace-badsys.log")"
    test "${strace_badsys_rc}" -ne 0 && test -s "${TEST_DIR}/strace-badsys.log"
    CHECK_RESULT $? 0 0 "strace invalid-syscall behavior mismatch, rc=${strace_badsys_rc}: $(cat "${TEST_DIR}/strace-badsys.log")"

    # Expected result 9: valgrind rejects an unknown tool.
    run_as_user valgrind --tool=nosuchtool /bin/true >"${TEST_DIR}/valgrind-badtool.log" 2>&1
    valgrind_badtool_rc=$?
    LOG_INFO "valgrind unknown-tool diagnostic: $(head -n 1 "${TEST_DIR}/valgrind-badtool.log")"
    test "${valgrind_badtool_rc}" -ne 0 && test -s "${TEST_DIR}/valgrind-badtool.log"
    CHECK_RESULT $? 0 0 "valgrind unknown-tool behavior mismatch, rc=${valgrind_badtool_rc}: $(cat "${TEST_DIR}/valgrind-badtool.log")"

    # Expected result 10: no segfault and no core dump newer than this run. The
    # lookup directories must exist for "0 new dumps" to mean anything; a vgcore
    # pattern in TEST_DIR would be the actual crash signature.
    core_dirs=0
    for d in /var/lib/systemd/coredump /var/crash; do
        [ -d "${d}" ] && core_dirs=$((core_dirs + 1))
    done
    core_count=$(find /var/lib/systemd/coredump /var/crash -maxdepth 1 -type f -newermt "${run_started}" 2>/dev/null | wc -l)
    segfault_hits=$(grep -ril "Segmentation fault" "${TEST_DIR}" | wc -l)
    LOG_INFO "leftover pids by name (diagnostic, may include other users): gdb='$(proc_pids_by_name gdb)' strace='$(proc_pids_by_name strace)' valgrind='$(proc_pids_by_name valgrind)'"
    test "${core_dirs}" -ge 1 && test "${core_count}" -eq 0 && test "${segfault_hits}" -eq 0
    CHECK_RESULT $? 0 0 "core dump dirs found=${core_dirs}, new core dumps since ${run_started}=${core_count}, segfault logs=${segfault_hits}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
