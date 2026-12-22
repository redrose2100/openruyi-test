#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G01: journalctl --verify accepts every journal file
# @TC     : TC-FT-LOG-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
DROPIN=/etc/systemd/journald.conf.d/99-ft-log-03.conf

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd journalctl systemctl
    mkdir -p /etc/systemd/journald.conf.d
    rm -f "${DROPIN}"
    printf '[Journal]\nStorage=persistent\n' >"${DROPIN}"
    snapshot_service systemd-journald
    systemctl restart systemd-journald >/dev/null 2>&1
    logger -t ftlog03 "verify-seed-$(date +%s)"
    sleep 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    journalctl --verify >/tmp/ft_log_03.verify 2>&1
    verify_rc=$?
    bad_lines=$(grep -cE 'FAIL|Corrupt|invalid' /tmp/ft_log_03.verify 2>/dev/null)
    LOG_INFO "verify_rc=${verify_rc} bad_lines=${bad_lines:-0} tail=$(tail -n 2 /tmp/ft_log_03.verify | tr '\n' ' ')"

    assert_eq "verify=${verify_rc} bad=${bad_lines:-0}" \
        "verify=0 bad=0" \
        "journalctl --verify must accept all persistent journal files (G01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${DROPIN}" /tmp/ft_log_03.verify
    systemctl restart systemd-journald >/dev/null 2>&1
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
