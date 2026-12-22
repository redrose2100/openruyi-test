#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H04: sshd -T reports the effective PermitRootLogin from the shipped config
# @TC     : TC-FT-AUTH-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd sshd
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    effective=$(sshd -T 2>/dev/null | awk '$1=="permitrootlogin" {print $2}' | head -n 1)
    value="${effective:-<none>}"
    sane=no
    case "${value}" in
    no | prohibit-password | without-password | forced-commands-only) sane=yes ;;
    esac
    LOG_INFO "effective_permitrootlogin='${value}' sane=${sane}"

    assert_eq "permitrootlogin=${value} sane=${sane}" \
        "permitrootlogin=${value} sane=yes" \
        "sshd -T must expose a valid permitrootlogin value; password login as root must not be 'yes' (H04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
