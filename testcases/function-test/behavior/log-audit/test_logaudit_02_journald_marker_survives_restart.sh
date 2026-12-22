#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G01: a persisted log line survives a journald restart
# @TC     : TC-FT-LOG-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
DROPIN=/etc/systemd/journald.conf.d/99-ft-log-02.conf
TAG=ftlog02

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd journalctl logger systemctl
    mkdir -p /etc/systemd/journald.conf.d
    rm -f "${DROPIN}"
    printf '[Journal]\nStorage=persistent\n' >"${DROPIN}"
    snapshot_service systemd-journald
    systemctl restart systemd-journald >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    marker="ft-log-02-$(date +%s)-$$"
    logger -t "${TAG}" "${marker}"
    sleep 1
    systemctl restart systemd-journald >/dev/null 2>&1
    sleep 2
    count=$(journalctl -b --no-pager -o cat -t "${TAG}" 2>/dev/null | grep -cF -- "${marker}")
    LOG_INFO "marker='${marker}' after_restart_count=${count}"

    assert_eq "marker_count=${count}" \
        "marker_count=1" \
        "the persisted marker ${marker} must survive systemctl restart systemd-journald (G01)"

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
