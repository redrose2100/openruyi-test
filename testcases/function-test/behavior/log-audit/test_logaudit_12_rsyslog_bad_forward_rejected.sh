#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G03: rsyslog rejects an out-of-range remote port while accepting a valid one
# @TC     : TC-FT-LOG-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=180
CONF=/etc/rsyslog.d/49-ft-log-12.conf

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v rsyslogd >/dev/null 2>&1 || DNF_INSTALL rsyslog
    require_cmd rsyslogd
    rm -f "${CONF}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '*.* @@127.0.0.1:99999\n' >"${CONF}"
    rsyslogd -N1 -f /etc/rsyslog.conf >/tmp/ft_log_12.bad 2>&1
    bad_rc=$?
    printf '*.* @@127.0.0.1:15142\n' >"${CONF}"
    rsyslogd -N1 -f /etc/rsyslog.conf >/tmp/ft_log_12.good 2>&1
    good_rc=$?
    LOG_INFO "bad_port_rc=${bad_rc} good_port_rc=${good_rc} bad_tail=$(tail -n 2 /tmp/ft_log_12.bad | tr '\n' ' ')"

    rejected=no
    accepted=no
    [ "${bad_rc}" -ne 0 ] && rejected=yes
    [ "${good_rc}" -eq 0 ] && accepted=yes
    assert_eq "bad_rejected=${rejected} good_accepted=${accepted}" \
        "bad_rejected=yes good_accepted=yes" \
        "rsyslogd -N1 must reject port 99999 and accept port 15142 (G03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${CONF}" /tmp/ft_log_12.bad /tmp/ft_log_12.good
    LOG_INFO "End to restore the test environment."
}

main "$@"
