#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G02: journalctl --disk-usage reports a positive size
# @TC     : TC-FT-LOG-05

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
DROPIN=/etc/systemd/journald.conf.d/99-ft-log-05.conf

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd journalctl systemctl logger
    mkdir -p /etc/systemd/journald.conf.d
    rm -f "${DROPIN}"
    printf '[Journal]\nStorage=persistent\n' >"${DROPIN}"
    snapshot_service systemd-journald
    systemctl restart systemd-journald >/dev/null 2>&1
    logger -t ftlog05 "usage-seed-$(date +%s)"
    sleep 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    journalctl --disk-usage >/tmp/ft_log_05.usage 2>&1
    usage_rc=$?
    human=$(grep -oE '[0-9]+(\.[0-9]+)?[KMGTP]?' /tmp/ft_log_05.usage | head -n 1)
    LOG_INFO "usage_rc=${usage_rc} human='${human}' output=$(tr '\n' ' ' </tmp/ft_log_05.usage)"

    positive=no
    case "${human}" in
    '' | 0 | 0B | 0*B) ;;
    *) positive=yes ;;
    esac
    assert_eq "usage_rc=${usage_rc} positive=${positive}" \
        "usage_rc=0 positive=yes" \
        "journalctl --disk-usage must report a positive journal size (G02): ${human:-none}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${DROPIN}" /tmp/ft_log_05.usage
    systemctl restart systemd-journald >/dev/null 2>&1
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
