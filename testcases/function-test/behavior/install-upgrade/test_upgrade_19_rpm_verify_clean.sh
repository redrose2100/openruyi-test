#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K04: the rpm package itself verifies clean after the transaction history
# @TC     : TC-FT-UPG-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=240
VERIFY_PKG=rpm

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd rpm
    require_pkg "${VERIFY_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpm -V "${VERIFY_PKG}" >/tmp/ft_upg_19_verify.log 2>&1
    verify_rc=$?
    out=$(tr '\n' '|' </tmp/ft_upg_19_verify.log)
    LOG_INFO "rpm_v_rc=${verify_rc} out='${out}'"

    assert_eq "rpm_v_rc=${verify_rc} output='${out}'" \
        "rpm_v_rc=0 output=''" \
        "rpm itself must verify with no missing or altered files after install/upgrade activity (K04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_upg_19_verify.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
