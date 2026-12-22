#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G05: a SIGSEGV crash is recorded by systemd-coredump
# @TC     : TC-FT-LOG-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
PATTERN_FILE=/etc/sysctl.d/99-ft-log-20-coredump.conf

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v coredumpctl >/dev/null 2>&1 || DNF_INSTALL systemd-coredump
    require_cmd coredumpctl systemctl sysctl
    snapshot_sysctl kernel.core_pattern || exit 1
    systemctl start systemd-coredump.socket >/dev/null 2>&1
    printf 'kernel.core_pattern = |/usr/lib/systemd/systemd-coredump %%P %%u %%g %%s %%t %%c %%h %%e\n' >"${PATTERN_FILE}"
    sysctl -q -w 'kernel.core_pattern=|/usr/lib/systemd/systemd-coredump %P %u %g %s %t %c %h %e' >/dev/null 2>&1
    LOG_INFO "core_pattern=$(sysctl -n kernel.core_pattern)"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    start_ts=$(date '+%Y-%m-%d %H:%M:%S')
    (ulimit -c unlimited; sh -c 'kill -SEGV $$' >/dev/null 2>&1) >/dev/null 2>&1
    sleep 3
    entries=$(coredumpctl --no-pager list --since "${start_ts}" 2>/dev/null | grep -cE '[[:space:]](sh|bash)[[:space:]]')
    list_tail=$(coredumpctl --no-pager list --since "${start_ts}" 2>/dev/null | tail -n 3 | tr '\n' '|')
    LOG_INFO "since='${start_ts}' coredump_entries=${entries} tail='${list_tail}'"

    recorded=no
    [ "${entries}" -ge 1 ] && recorded=yes
    assert_eq "coredump_recorded=${recorded}" \
        "coredump_recorded=yes" \
        "a SIGSEGV crash must appear in coredumpctl within this run's time window (G05): entries=${entries}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${PATTERN_FILE}"
    restore_sysctl
    LOG_INFO "End to restore the test environment."
}

main "$@"
