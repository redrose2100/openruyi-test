#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H05: chage -M sets the maximum password age and chage -l reports it
# @TC     : TC-FT-AUTH-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
MAX_DAYS=90

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd useradd chage
    tmp_user ft_auth_20_user || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    chage -M "${MAX_DAYS}" "${TMP_USER}" >/dev/null 2>&1
    chage_rc=$?
    reported=$(chage -l "${TMP_USER}" 2>/dev/null | awk -F: '/Maximum number of days/ {gsub(/[[:space:]]/, "", $2); print $2}')
    LOG_INFO "chage_rc=${chage_rc} max_days_reported='${reported}' expected=${MAX_DAYS}"

    assert_eq "chage_rc=${chage_rc} max_days='${reported}'" \
        "chage_rc=0 max_days='${MAX_DAYS}'" \
        "chage -M ${MAX_DAYS} must be readable back from chage -l (H05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    LOG_INFO "End to restore the test environment."
}

main "$@"
