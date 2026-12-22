#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G02: journalctl --vacuum-size brings the journal under the bound
# @TC     : TC-FT-LOG-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
DROPIN=/etc/systemd/journald.conf.d/99-ft-log-06.conf

function usage_bytes() {
    local out human num suffix
    out=$(journalctl --disk-usage 2>/dev/null)
    human=$(printf '%s\n' "${out}" | grep -oE '[0-9]+(\.[0-9]+)?[KMGTP]?' | head -n 1)
    num=$(printf '%s' "${human}" | sed 's/[^0-9.]//g')
    suffix=$(printf '%s' "${human}" | sed 's/[0-9.]//g')
    [ -n "${num}" ] || num=0
    case "${suffix}" in
    K) num=$(awk -v n="${num}" 'BEGIN {printf "%.0f", n * 1024}') ;;
    M) num=$(awk -v n="${num}" 'BEGIN {printf "%.0f", n * 1024 * 1024}') ;;
    G) num=$(awk -v n="${num}" 'BEGIN {printf "%.0f", n * 1024 * 1024 * 1024}') ;;
    *) num=$(awk -v n="${num}" 'BEGIN {printf "%.0f", n}') ;;
    esac
    printf '%s' "${num}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd journalctl systemctl systemd-cat
    mkdir -p /etc/systemd/journald.conf.d
    rm -f "${DROPIN}"
    printf '[Journal]\nStorage=persistent\nSystemMaxUse=16M\nCompress=no\n' >"${DROPIN}"
    snapshot_service systemd-journald
    systemctl restart systemd-journald >/dev/null 2>&1
    payload=$(printf 'x%.0s' $(seq 1 180))
    for i in $(seq 1 8000); do
        printf 'ft-log-06 seed=%05d %s\n' "${i}" "${payload}"
    done | systemd-cat -t ftlog06
    sleep 2
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before=$(usage_bytes)
    journalctl --vacuum-size=1M >/tmp/ft_log_06.vacuum 2>&1
    vacuum_rc=$?
    after=$(usage_bytes)
    LOG_INFO "before=${before} vacuum_rc=${vacuum_rc} after=${after}"

    bounded=no
    if [ "${after}" -le 2097152 ]; then
        bounded=yes
    fi
    assert_eq "vacuum=${vacuum_rc} bounded=${bounded}" \
        "vacuum=0 bounded=yes" \
        "journalctl --vacuum-size=1M must reduce the journal to at most 2 MiB (G02): after=${after}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${DROPIN}" /tmp/ft_log_06.vacuum
    systemctl restart systemd-journald >/dev/null 2>&1
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
