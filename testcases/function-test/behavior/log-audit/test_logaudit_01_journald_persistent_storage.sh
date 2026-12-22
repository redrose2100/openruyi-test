#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G01: Storage=persistent creates the on-disk journal file
# @TC     : TC-FT-LOG-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
DROPIN=/etc/systemd/journald.conf.d/99-ft-log-01.conf

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd journalctl systemctl logger
    mkdir -p /etc/systemd/journald.conf.d
    rm -f "${DROPIN}"
    printf '[Journal]\nStorage=persistent\n' >"${DROPIN}"
    snapshot_service systemd-journald
    systemctl restart systemd-journald >/dev/null 2>&1
    logger -t ftlog01 "seed-$(date +%s)"
    sleep 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mid=$(cat /etc/machine-id 2>/dev/null)
    journal_file="/var/log/journal/${mid}/system.journal"
    file_yes=no
    [ -f "${journal_file}" ] && file_yes=yes
    journalctl -b --no-pager -n 1 >/dev/null 2>&1
    query_rc=$?
    LOG_INFO "journal_file=${journal_file} exists=${file_yes} query_rc=${query_rc}"

    assert_eq "exists=${file_yes} query=${query_rc}" \
        "exists=yes query=0" \
        "Storage=persistent must create ${journal_file} and keep journald queryable (G01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${DROPIN}"
    systemctl restart systemd-journald >/dev/null 2>&1
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
