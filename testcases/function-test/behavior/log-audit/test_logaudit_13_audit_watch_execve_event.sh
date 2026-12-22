#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G04: an execute watch produces an ausearch event for /usr/bin/true
# @TC     : TC-FT-LOG-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
KEY=ft_log_13
TARGET=/usr/bin/true

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v auditctl >/dev/null 2>&1 || DNF_INSTALL audit
    require_cmd auditctl ausearch
    [ -x "${TARGET}" ] || { LOG_ERROR "Precondition failed: ${TARGET} is not executable"; exit 1; }
    snapshot_service auditd
    AUDITD_START || { LOG_ERROR "Precondition failed: auditd cannot start"; exit 1; }
    auditctl -W "${TARGET}" -p x -k "${KEY}" >/dev/null 2>&1
    START_TS=$(date '+%m/%d/%Y %H:%M:%S')
    LOG_INFO "watch installed, start_ts='${START_TS}'"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    "${TARGET}" >/dev/null 2>&1
    sleep 2
    ausearch -k "${KEY}" -ts "${START_TS}" -i >/tmp/ft_log_13.ausearch 2>&1
    ausearch_rc=$?
    events=$(grep -c 'type=SYSCALL' /tmp/ft_log_13.ausearch 2>/dev/null)
    exe_hits=$(grep -c 'exe="/usr/bin/true"' /tmp/ft_log_13.ausearch 2>/dev/null)
    LOG_INFO "ausearch_rc=${ausearch_rc} syscall_events=${events} exe_hits=${exe_hits}"

    found=no
    if [ "${events}" -ge 1 ] && [ "${exe_hits}" -ge 1 ]; then
        found=yes
    fi
    assert_eq "audit_event_found=${found}" \
        "audit_event_found=yes" \
        "ausearch -k ${KEY} in this run's window must show the ${TARGET} execve event (G04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    auditctl -W "${TARGET}" -p x -k "${KEY}" >/dev/null 2>&1
    rm -f /tmp/ft_log_13.ausearch
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
