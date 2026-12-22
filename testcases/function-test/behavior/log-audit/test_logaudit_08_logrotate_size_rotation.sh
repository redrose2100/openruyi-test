#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G02: a size-based logrotate rule rotates the log and keeps the bound
# @TC     : TC-FT-LOG-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=240
LOG=/var/log/ft-log-08.log
CONF=/etc/logrotate.d/ft-log-08
STATE=/tmp/ft_log_08.state

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v logrotate >/dev/null 2>&1 || DNF_INSTALL logrotate
    require_cmd logrotate stat truncate
    rm -f "${LOG}" "${LOG}.1" "${LOG}.2" "${CONF}" "${STATE}"
    truncate -s 200K "${LOG}" || exit 1
    cat >"${CONF}" <<'CONFEOF'
/var/log/ft-log-08.log {
    size 100k
    rotate 2
    missingok
    notifempty
    copytruncate
}
CONFEOF
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    logrotate -f -s "${STATE}" "${CONF}" >/tmp/ft_log_08.logrotate 2>&1
    rotate_rc=$?
    rotated_yes=no
    [ -f "${LOG}.1" ] && rotated_yes=yes
    current_size=$(stat -c '%s' "${LOG}" 2>/dev/null)
    LOG_INFO "rotate_rc=${rotate_rc} rotated_file=${rotated_yes} current_size=${current_size:-missing} output=$(tr '\n' ' ' </tmp/ft_log_08.logrotate)"

    within_bound=no
    if [ -n "${current_size}" ] && [ "${current_size}" -le 102400 ]; then
        within_bound=yes
    fi
    assert_eq "rotate=${rotate_rc} rotated=${rotated_yes} within_100k=${within_bound}" \
        "rotate=0 rotated=yes within_100k=yes" \
        "logrotate must rotate a 200 KiB file at size 100k and truncate the live log (G02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${LOG}" "${LOG}.1" "${LOG}.2" "${CONF}" "${STATE}" /tmp/ft_log_08.logrotate
    LOG_INFO "End to restore the test environment."
}

main "$@"
