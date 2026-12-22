#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G04: after an auditd reload the watch still produces events
# @TC     : TC-FT-LOG-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
KEY=ft_log_16
TARGET=/tmp/ft-log-16-file

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v auditctl >/dev/null 2>&1 || DNF_INSTALL audit
    require_cmd auditctl ausearch
    snapshot_service auditd
    AUDITD_START || { LOG_ERROR "Precondition failed: auditd cannot start"; exit 1; }
    rm -f "${TARGET}"
    auditctl -w "${TARGET}" -p wa -k "${KEY}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    AUDITD_RELOAD
    reload_rc=$?
    sleep 2
    START_TS=$(date '+%m/%d/%Y %H:%M:%S')
    printf 'after-reload\n' >"${TARGET}"
    sleep 2
    rule_present=no
    auditctl -l 2>/dev/null | grep -q -- "${KEY}" && rule_present=yes
    events=$(ausearch -k "${KEY}" -ts "${START_TS}" -i 2>/dev/null | grep -c "name=\"${TARGET}\"")
    LOG_INFO "reload_rc=${reload_rc} rule_present=${rule_present} post_reload_events=${events}"

    healthy=no
    if [ "${reload_rc}" -eq 0 ] && [ "${rule_present}" = "yes" ] && [ "${events}" -ge 1 ]; then
        healthy=yes
    fi
    assert_eq "healthy=${healthy}" \
        "healthy=yes" \
        "auditd reload must keep key ${KEY} loaded and still emit events (G04): rule=${rule_present} events=${events}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    auditctl -W "${TARGET}" -p wa -k "${KEY}" >/dev/null 2>&1
    rm -f "${TARGET}"
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
