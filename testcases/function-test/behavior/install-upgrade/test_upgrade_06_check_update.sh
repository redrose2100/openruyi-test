#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K02: check-update completes and reports the upgrade candidate count
# @TC     : TC-FT-UPG-06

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

    dnf -q check-update >/tmp/ft_upg_06_check.log 2>&1
    check_rc=$?
    candidate_lines=$(grep -cE '^[A-Za-z0-9_.+-]+[[:space:]]+[A-Za-z0-9_.:+-]+[[:space:]]+[A-Za-z0-9_.:+-]+$' /tmp/ft_upg_06_check.log 2>/dev/null)
    acceptable=no
    case "${check_rc}" in
    0 | 100) acceptable=yes ;;
    esac
    LOG_INFO "check_update_rc=${check_rc} candidates=${candidate_lines} acceptable=${acceptable} tail=$(tail -n 2 /tmp/ft_upg_06_check.log | tr '\n' '|')"

    assert_eq "check_update_rc=${check_rc} acceptable=${acceptable}" \
        "check_update_rc=${check_rc} acceptable=yes" \
        "dnf check-update must return 0 (up to date) or 100 (updates available), never an error (K02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_upg_06_check.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
