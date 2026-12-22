#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K04: rpm --verifydb finds the package database consistent
# @TC     : TC-FT-UPG-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=240

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd rpm
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpm --verifydb >/tmp/ft_upg_09_verifydb.log 2>&1
    verifydb_rc=$?
    LOG_INFO "rpm_verifydb_rc=${verifydb_rc} out=$(tail -n 3 /tmp/ft_upg_09_verifydb.log | tr '\n' '|')"

    assert_eq "rpm_verifydb_rc=${verifydb_rc}" \
        "rpm_verifydb_rc=0" \
        "an upgrade must leave an rpm database that passes rpm --verifydb (K04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_upg_09_verifydb.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
