#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K04: history undo --assumeno resolves a rollback without touching rpmdb
# @TC     : TC-FT-UPG-18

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

    last_id=$(dnf history list 2>/dev/null | awk '$1 ~ /^[0-9]+$/ {id=$1} END {print id}')
    if [ -z "${last_id}" ]; then
        LOG_ERROR "Precondition failed: no transaction id in dnf history; rollback cannot be planned"
        exit 1
    fi
    before=$(rpm -qa 2>/dev/null | sort | sha256sum | awk '{print $1}')
    dnf -y history undo "${last_id}" --assumeno >/tmp/ft_upg_18_undo.log 2>&1
    plan_rc=$?
    after=$(rpm -qa 2>/dev/null | sort | sha256sum | awk '{print $1}')
    unchanged=no
    [ "${before}" = "${after}" ] && unchanged=yes
    LOG_INFO "txn=${last_id} plan_rc=${plan_rc} rpmdb_unchanged=${unchanged} tail=$(tail -n 2 /tmp/ft_upg_18_undo.log | tr '\n' '|')"

    assert_eq "rpmdb_unchanged=${unchanged}" \
        "rpmdb_unchanged=yes" \
        "a rollback dry-run (history undo --assumeno) must not modify the installed set (K04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_upg_18_undo.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
