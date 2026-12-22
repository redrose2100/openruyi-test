#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G02: SystemMaxFileSize=1M makes a 2 MiB burst span multiple files
# @TC     : TC-FT-LOG-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=300
DROPIN=/etc/systemd/journald.conf.d/99-ft-log-07.conf

function journal_files() {
    local mid dir
    mid=$(cat /etc/machine-id 2>/dev/null)
    dir="/var/log/journal/${mid}"
    find "${dir}" -maxdepth 1 -name '*.journal' 2>/dev/null | wc -l
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd journalctl systemctl systemd-cat
    mkdir -p /etc/systemd/journald.conf.d
    rm -f "${DROPIN}"
    printf '[Journal]\nStorage=persistent\nSystemMaxUse=8M\nSystemMaxFileSize=1M\nCompress=no\n' >"${DROPIN}"
    snapshot_service systemd-journald
    systemctl restart systemd-journald >/dev/null 2>&1
    journalctl --rotate >/dev/null 2>&1
    sleep 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before=$(journal_files)
    payload=$(printf 'x%.0s' $(seq 1 180))
    for i in $(seq 1 8000); do
        printf 'ft-log-07 line=%05d %s\n' "${i}" "${payload}"
    done | systemd-cat -t ftlog07
    sleep 2
    after=$(journal_files)
    delta=$((after - before))
    LOG_INFO "journal_files_before=${before} after=${after} delta=${delta}"

    rotated=no
    [ "${delta}" -ge 2 ] && rotated=yes
    assert_eq "rotated=${rotated}" \
        "rotated=yes" \
        "a ~2 MiB burst must create at least two new 1 MiB journal files (G02): delta=${delta}"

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
