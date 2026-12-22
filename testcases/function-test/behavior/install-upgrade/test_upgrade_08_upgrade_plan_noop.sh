#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K02: an upgrade plan resolves without changing the installed set
# @TC     : TC-FT-UPG-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给仓库元数据刷新，单例不重启、不改引导。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before=$(rpm -qa 2>/dev/null | sort | sha256sum | awk '{print $1}')
    dnf -y upgrade --assumeno >/tmp/ft_upg_08_plan.log 2>&1
    plan_rc=$?
    after=$(rpm -qa 2>/dev/null | sort | sha256sum | awk '{print $1}')
    planned=$(grep -cE '^[[:space:]]*(Upgrading|Installing|Downgrading):' /tmp/ft_upg_08_plan.log 2>/dev/null)
    unchanged=no
    [ "${before}" = "${after}" ] && unchanged=yes
    LOG_INFO "plan_rc=${plan_rc} planned_actions=${planned} rpmdb_unchanged=${unchanged}"

    assert_eq "rpmdb_unchanged=${unchanged}" \
        "rpmdb_unchanged=yes" \
        "an --assumeno upgrade must only resolve the transaction and leave the rpmdb intact (K02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_upg_08_plan.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
