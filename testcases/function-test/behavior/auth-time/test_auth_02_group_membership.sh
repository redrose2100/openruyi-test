#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H01: usermod -aG makes the supplementary group visible to id/getent
# @TC     : TC-FT-AUTH-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
SUPP_GROUP=ft_auth_02_grp

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd useradd groupadd usermod id getent
    groupdel "${SUPP_GROUP}" >/dev/null 2>&1
    groupadd "${SUPP_GROUP}" || { LOG_ERROR "Precondition failed: groupadd ${SUPP_GROUP} failed"; exit 1; }
    tmp_user ft_auth_02_user || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    usermod -aG "${SUPP_GROUP}" "${TMP_USER}" >/dev/null 2>&1
    usermod_rc=$?
    group_line=$(getent group "${SUPP_GROUP}" 2>/dev/null)
    gid_members=$(printf '%s\n' "${group_line}" | cut -d: -f4)
    id_groups=$(id -nG "${TMP_USER}" 2>/dev/null | tr ' ' '\n' | grep -cxF -- "${SUPP_GROUP}")
    LOG_INFO "usermod_rc=${usermod_rc} group='${group_line}' gid_members='${gid_members}' id_hits=${id_groups}"

    assert_eq "usermod=${usermod_rc} in_group_db=${id_groups}" \
        "usermod=0 in_group_db=1" \
        "usermod -aG must add ${TMP_USER} to ${SUPP_GROUP} in /etc/group (H01): line='${group_line}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    groupdel "${SUPP_GROUP}" >/dev/null 2>&1
    LOG_INFO "End to restore the test environment."
}

main "$@"
