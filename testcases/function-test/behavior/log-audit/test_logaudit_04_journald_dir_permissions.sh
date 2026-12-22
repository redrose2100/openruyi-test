#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G01: /var/log/journal is 2755 and owned by the journal group
# @TC     : TC-FT-LOG-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
DROPIN=/etc/systemd/journald.conf.d/99-ft-log-04.conf

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd journalctl systemctl stat
    mkdir -p /etc/systemd/journald.conf.d
    rm -f "${DROPIN}"
    printf '[Journal]\nStorage=persistent\n' >"${DROPIN}"
    snapshot_service systemd-journald
    systemctl restart systemd-journald >/dev/null 2>&1
    logger -t ftlog04 "perm-seed-$(date +%s)"
    sleep 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mode=missing
    group=missing
    if [ -d /var/log/journal ]; then
        mode=$(stat -c '%a' /var/log/journal 2>/dev/null)
        group=$(stat -c '%G' /var/log/journal 2>/dev/null)
    fi
    LOG_INFO "mode=${mode} group=${group}"

    assert_eq "mode=${mode} group=${group}" \
        "mode=2755 group=systemd-journal" \
        "/var/log/journal must be mode 2755 and group systemd-journal (G01)"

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
