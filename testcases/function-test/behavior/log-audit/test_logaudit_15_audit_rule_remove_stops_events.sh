#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G04: removing the watch stops new events for that key
# @TC     : TC-FT-LOG-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
KEY=ft_log_15
TARGET=/tmp/ft-log-15-file

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v auditctl >/dev/null 2>&1 || DNF_INSTALL audit
    require_cmd auditctl ausearch
    snapshot_service auditd
    AUDITD_START || { LOG_ERROR "Precondition failed: auditd cannot start"; exit 1; }
    rm -f "${TARGET}"
    auditctl -w "${TARGET}" -p wa -k "${KEY}" >/dev/null 2>&1
    FIRST_TS=$(date '+%m/%d/%Y %H:%M:%S')
    printf 'before-remove\n' >"${TARGET}"
    sleep 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before_events=$(ausearch -k "${KEY}" -ts "${FIRST_TS}" -i 2>/dev/null | grep -c "name=\"${TARGET}\"")
    auditctl -W "${TARGET}" -p wa -k "${KEY}" >/dev/null 2>&1
    sleep 1
    SECOND_TS=$(date '+%m/%d/%Y %H:%M:%S')
    printf 'after-remove\n' >"${TARGET}"
    sleep 1
    after_events=$(ausearch -k "${KEY}" -ts "${SECOND_TS}" -i 2>/dev/null | grep -c "name=\"${TARGET}\"")
    LOG_INFO "before_remove_events=${before_events} after_remove_events=${after_events}"

    controlled=no
    if [ "${before_events}" -ge 1 ] && [ "${after_events}" -eq 0 ]; then
        controlled=yes
    fi
    assert_eq "controlled=${controlled}" \
        "controlled=yes" \
        "the watch must record before removal and stop recording after auditctl -W (G04): before=${before_events} after=${after_events}"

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
