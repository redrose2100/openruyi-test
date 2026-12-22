#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H01: groupadd/groupdel keep /etc/group and /etc/gshadow in step
# @TC     : TC-FT-AUTH-28

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
TEST_GROUP=ft_auth_28_grp

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd groupadd groupdel getent
    groupdel "${TEST_GROUP}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    add_rc=0
    groupadd "${TEST_GROUP}" || add_rc=$?
    group_hits=$(getent group "${TEST_GROUP}" 2>/dev/null | wc -l | tr -d ' ')
    gshadow_hits=$(getent gshadow "${TEST_GROUP}" 2>/dev/null | wc -l | tr -d ' ')
    groupdel "${TEST_GROUP}" >/dev/null 2>&1
    gone_group=$(getent group "${TEST_GROUP}" 2>/dev/null | wc -l | tr -d ' ')
    gone_gshadow=$(getent gshadow "${TEST_GROUP}" 2>/dev/null | wc -l | tr -d ' ')
    LOG_INFO "add_rc=${add_rc} group=${group_hits} gshadow=${gshadow_hits} after_del_group=${gone_group} after_del_gshadow=${gone_gshadow}"

    assert_eq "add=${add_rc} group=${group_hits} gshadow=${gshadow_hits} del_group=${gone_group} del_gshadow=${gone_gshadow}" \
        "add=0 group=1 gshadow=1 del_group=0 del_gshadow=0" \
        "groupadd must create both /etc/group and /etc/gshadow entries, groupdel must remove both (H01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    groupdel "${TEST_GROUP}" >/dev/null 2>&1
    LOG_INFO "End to restore the test environment."
}

main "$@"
