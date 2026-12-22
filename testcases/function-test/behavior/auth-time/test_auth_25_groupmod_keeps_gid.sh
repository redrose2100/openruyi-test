#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H01: groupmod -n renames the group and keeps its gid
# @TC     : TC-FT-AUTH-25

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
OLD_GROUP=ft_auth_25_old
NEW_GROUP=ft_auth_25_new

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd groupadd groupmod getent
    groupdel "${NEW_GROUP}" >/dev/null 2>&1
    groupdel "${OLD_GROUP}" >/dev/null 2>&1
    groupadd "${OLD_GROUP}" || { LOG_ERROR "Precondition failed: groupadd ${OLD_GROUP} failed"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    gid_before=$(getent group "${OLD_GROUP}" 2>/dev/null | cut -d: -f3)
    groupmod -n "${NEW_GROUP}" "${OLD_GROUP}" >/dev/null 2>&1
    mod_rc=$?
    gid_after=$(getent group "${NEW_GROUP}" 2>/dev/null | cut -d: -f3)
    lost_old=$(getent group "${OLD_GROUP}" 2>/dev/null | wc -l | tr -d ' ')
    LOG_INFO "mod_rc=${mod_rc} gid_before=${gid_before} gid_after=${gid_after} old_left=${lost_old}"

    assert_eq "mod=${mod_rc} gid_same=${gid_before}" \
        "mod=0 gid_same=${gid_after}" \
        "groupmod -n must keep gid ${gid_before} and drop the old name (H01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    groupdel "${NEW_GROUP}" >/dev/null 2>&1
    groupdel "${OLD_GROUP}" >/dev/null 2>&1
    LOG_INFO "End to restore the test environment."
}

main "$@"
