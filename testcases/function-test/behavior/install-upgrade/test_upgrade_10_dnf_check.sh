#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K04: dnf check reports a consistent dependency closure after the run
# @TC     : TC-FT-UPG-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给仓库元数据刷新，单例不重启、不改引导。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -q check >/tmp/ft_upg_10_check.log 2>&1
    check_rc=$?
    problems=$(grep -cE 'has missing requires|is duplicated|conflicts with' /tmp/ft_upg_10_check.log 2>/dev/null)
    consistent=no
    [ "${check_rc}" -eq 0 ] && [ "${problems}" -eq 0 ] && consistent=yes
    LOG_INFO "dnf_check_rc=${check_rc} problems=${problems} out=$(tail -n 3 /tmp/ft_upg_10_check.log | tr '\n' '|')"

    assert_eq "dnf_check_rc=${check_rc} problems=${problems}" \
        "dnf_check_rc=0 problems=0" \
        "dnf check must report no missing requires or duplicate packages (K04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_upg_10_check.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
