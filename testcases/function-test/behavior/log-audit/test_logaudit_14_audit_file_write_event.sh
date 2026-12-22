#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G04: a -p wa watch records the write to the watched file
# @TC     : TC-FT-LOG-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
KEY=ft_log_14
TARGET=/tmp/ft-log-14-file

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v auditctl >/dev/null 2>&1 || DNF_INSTALL audit
    require_cmd auditctl ausearch
    snapshot_service auditd
    AUDITD_START || { LOG_ERROR "Precondition failed: auditd cannot start"; exit 1; }
    rm -f "${TARGET}"
    auditctl -w "${TARGET}" -p wa -k "${KEY}" >/dev/null 2>&1
    START_TS=$(date '+%m/%d/%Y %H:%M:%S')
    LOG_INFO "watch=${TARGET} start_ts='${START_TS}'"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'ft-log-14 payload %s\n' "$(date +%s)" >"${TARGET}"
    sleep 2
    ausearch -k "${KEY}" -ts "${START_TS}" -i >/tmp/ft_log_14.ausearch 2>&1
    ausearch_rc=$?
    name_hits=$(grep -c "name=\"${TARGET}\"" /tmp/ft_log_14.ausearch 2>/dev/null)
    write_hits=$(grep -c 'perm=.*w' /tmp/ft_log_14.ausearch 2>/dev/null)
    LOG_INFO "ausearch_rc=${ausearch_rc} name_hits=${name_hits} write_hits=${write_hits}"

    found=no
    if [ "${name_hits}" -ge 1 ]; then
        found=yes
    fi
    assert_eq "write_event_found=${found}" \
        "write_event_found=yes" \
        "ausearch must show the write event for ${TARGET} under key ${KEY} (G04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    auditctl -W "${TARGET}" -p wa -k "${KEY}" >/dev/null 2>&1
    rm -f "${TARGET}" /tmp/ft_log_14.ausearch
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
