#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H01: userdel removes passwd, shadow and private group entries
# @TC     : TC-FT-AUTH-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd useradd userdel getent
    tmp_user ft_auth_04_user || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    userdel -r "${TMP_USER}" >/dev/null 2>&1
    del_rc=$?
    passwd_hits=$(getent passwd "${TMP_USER}" 2>/dev/null | wc -l | tr -d ' ')
    group_hits=$(getent group "${TMP_USER}" 2>/dev/null | wc -l | tr -d ' ')
    shadow_hits=$(getent shadow "${TMP_USER}" 2>/dev/null | wc -l | tr -d ' ')
    LOG_INFO "userdel_rc=${del_rc} passwd_hits=${passwd_hits} group_hits=${group_hits} shadow_hits=${shadow_hits}"

    assert_eq "del=${del_rc} passwd=${passwd_hits} group=${group_hits} shadow=${shadow_hits}" \
        "del=0 passwd=0 group=0 shadow=0" \
        "userdel -r must remove passwd/shadow entries and the private group (H01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    userdel -rf "${TMP_USER}" >/dev/null 2>&1
    groupdel "${TMP_USER}" >/dev/null 2>&1
    cleanup_fixture
    LOG_INFO "End to restore the test environment."
}

main "$@"
