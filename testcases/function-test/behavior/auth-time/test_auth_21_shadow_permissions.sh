#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H05: /etc/shadow is root-owned and not group/world readable
# @TC     : TC-FT-AUTH-21

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
SHADOW=/etc/shadow

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd stat
    if [ ! -f "${SHADOW}" ]; then
        LOG_ERROR "Precondition failed: ${SHADOW} is missing on this distro"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mode=$(stat -c '%a' "${SHADOW}" 2>/dev/null)
    owner=$(stat -c '%U' "${SHADOW}" 2>/dev/null)
    group=$(stat -c '%G' "${SHADOW}" 2>/dev/null)
    readable=no
    case "${mode}" in
    0 | 00 | 000 | 0000 | 400 | 0400) readable=yes ;;
    esac
    LOG_INFO "shadow mode=${mode} owner=${owner} group=${group} restricted=${readable}"

    assert_eq "mode=${mode} owner=${owner} group=${group} restricted=${readable}" \
        "mode=${mode} owner=root group=root restricted=yes" \
        "/etc/shadow must be root:root with mode 0000 or 0400 (H05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
