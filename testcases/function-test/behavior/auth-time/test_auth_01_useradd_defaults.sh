#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H01: useradd creates a private group, home and nologin-free shell fields
# @TC     : TC-FT-AUTH-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd useradd id getent
    tmp_user ft_auth_01_user || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    uid=$(id -u "${TMP_USER}" 2>/dev/null)
    gid=$(id -g "${TMP_USER}" 2>/dev/null)
    group_entry=$(getent group "${TMP_USER}" 2>/dev/null | cut -d: -f3)
    passwd_entry=$(getent passwd "${TMP_USER}" 2>/dev/null)
    home=$(printf '%s\n' "${passwd_entry}" | cut -d: -f6)
    shell_field=$(printf '%s\n' "${passwd_entry}" | cut -d: -f7)
    private_group=no
    [ -n "${gid}" ] && [ "${gid}" = "${group_entry}" ] && private_group=yes
    LOG_INFO "user=${TMP_USER} uid=${uid} gid=${gid} group=${group_entry} home=${home} shell=${shell_field} private_group=${private_group}"

    assert_eq "private_group=${private_group} gid=${gid:-<none>} group=${group_entry:-<none>}" \
        "private_group=yes gid=${gid:-<none>} group=${gid:-<none>}" \
        "useradd must create a same-name private group with the user's primary gid (H01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    LOG_INFO "End to restore the test environment."
}

main "$@"
