#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G03: a local5.* rule routes the message to its own file
# @TC     : TC-FT-LOG-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
CONF=/etc/rsyslog.d/49-ft-log-09.conf
OUT=/var/log/ft-log-09.log
TAG=ftlog09

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v rsyslogd >/dev/null 2>&1 || DNF_INSTALL rsyslog
    require_cmd rsyslogd logger systemctl
    rm -f "${CONF}" "${OUT}"
    cat >"${CONF}" <<'CONFEOF'
local5.* /var/log/ft-log-09.log
CONFEOF
    snapshot_service rsyslog
    systemctl restart rsyslog >/dev/null 2>&1
    systemctl is-active --quiet rsyslog || { LOG_ERROR "Precondition failed: rsyslog is not active after restart"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    marker="ft-log-09-$(date +%s)-$$"
    logger -p local5.info -t "${TAG}" "${marker}"
    found=0
    for _try in $(seq 1 10); do
        found=$(grep -cF -- "${marker}" "${OUT}" 2>/dev/null)
        [ "${found}" -ge 1 ] && break
        sleep 1
    done
    LOG_INFO "marker='${marker}' file=${OUT} found=${found}"

    assert_eq "found=${found}" \
        "found=1" \
        "the local5.* rule must write ${marker} into ${OUT} (G03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${CONF}" "${OUT}"
    systemctl restart rsyslog >/dev/null 2>&1
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
