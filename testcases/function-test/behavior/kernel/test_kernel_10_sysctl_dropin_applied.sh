#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F01: a sysctl.d drop-in is the effective source of the runtime value
# @TC     : TC-FT-KERN-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
KEY=kernel.pid_max
DROPIN=/etc/sysctl.d/99-ft-kernel-10.conf

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd sysctl
    snapshot_sysctl "${KEY}" || exit 1
    original=$(sysctl -n "${KEY}" 2>/dev/null)
    if [ "${original}" -lt 200000 ] 2>/dev/null; then
        TARGET=300000
    else
        TARGET=120000
    fi
    rm -f "${DROPIN}"
    LOG_INFO "kernel pid_max original=${original} target=${TARGET}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '%s = %s\n' "${KEY}" "${TARGET}" >"${DROPIN}"
    sysctl --system >/tmp/ft_kernel_10.system 2>&1
    system_rc=$?
    actual=$(sysctl -n "${KEY}" 2>/dev/null)
    LOG_INFO "sysctl_system_rc=${system_rc} actual=${actual} target=${TARGET}"

    applied=no
    [ "${system_rc}" -eq 0 ] && [ "${actual}" = "${TARGET}" ] && applied=yes
    assert_eq "applied=${applied}" \
        "applied=yes" \
        "${DROPIN} setting ${KEY}=${TARGET} must be applied by sysctl --system (F01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${DROPIN}"
    restore_sysctl
    rm -f /tmp/ft_kernel_10.system
    LOG_INFO "End to restore the test environment."
}

main "$@"
