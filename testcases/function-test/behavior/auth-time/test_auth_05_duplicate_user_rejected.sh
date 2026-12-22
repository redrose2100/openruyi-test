#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H01: useradd refuses a duplicate name and leaves one passwd entry
# @TC     : TC-FT-AUTH-05

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd useradd getent
    tmp_user ft_auth_05_user || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    useradd -M -s /sbin/nologin "${TMP_USER}" >/tmp/ft_auth_05_useradd.log 2>&1
    dup_rc=$?
    entries=$(getent passwd "${TMP_USER}" 2>/dev/null | wc -l | tr -d ' ')
    LOG_INFO "second_useradd_rc=${dup_rc} passwd_entries=${entries} log=$(tail -n 2 /tmp/ft_auth_05_useradd.log | tr '\n' '|')"

    rejected=no
    [ "${dup_rc}" -ne 0 ] && rejected=yes
    assert_eq "duplicate_rejected=${rejected} passwd_entries=${entries}" \
        "duplicate_rejected=yes passwd_entries=1" \
        "useradd must reject an existing name and keep exactly one passwd entry (H01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_auth_05_useradd.log
    cleanup_fixture
    LOG_INFO "End to restore the test environment."
}

main "$@"
