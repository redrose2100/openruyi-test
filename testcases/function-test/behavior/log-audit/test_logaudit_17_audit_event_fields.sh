#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G04: the execve audit record carries type/exe/pid/arch fields
# @TC     : TC-FT-LOG-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
KEY=ft_log_17
TARGET=/usr/bin/true

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v auditctl >/dev/null 2>&1 || DNF_INSTALL audit
    require_cmd auditctl ausearch
    [ -x "${TARGET}" ] || { LOG_ERROR "Precondition failed: ${TARGET} is not executable"; exit 1; }
    snapshot_service auditd
    AUDITD_START || { LOG_ERROR "Precondition failed: auditd cannot start"; exit 1; }
    auditctl -w "${TARGET}" -p x -k "${KEY}" >/dev/null 2>&1
    START_TS=$(date '+%m/%d/%Y %H:%M:%S')
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    "${TARGET}" >/dev/null 2>&1
    sleep 2
    ausearch -k "${KEY}" -ts "${START_TS}" -i >/tmp/ft_log_17.ausearch 2>&1
    record=$(head -n 20 /tmp/ft_log_17.ausearch)
    LOG_INFO "record='${record}'"

    fields=0
    for field in 'type=SYSCALL' 'exe="/usr/bin/true"' 'pid=' 'arch='; do
        printf '%s\n' "${record}" | grep -qF -- "${field}" && fields=$((fields + 1))
    done
    LOG_INFO "required_fields_present=${fields}/4"

    complete=no
    [ "${fields}" -ge 4 ] && complete=yes
    assert_eq "fields_present=${fields} complete=${complete}" \
        "fields_present=4 complete=yes" \
        "the execve audit record must expose type/exe/pid/arch for ausearch consumers (G04): fields=${fields}/4"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    auditctl -W "${TARGET}" -p x -k "${KEY}" >/dev/null 2>&1
    rm -f /tmp/ft_log_17.ausearch
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
