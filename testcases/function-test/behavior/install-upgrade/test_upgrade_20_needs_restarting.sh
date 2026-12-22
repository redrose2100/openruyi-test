#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K04: needs-restarting answers with the documented 0/1 reboot verdict
# @TC     : TC-FT-UPG-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd needs-restarting
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    needs-restarting -r >/tmp/ft_upg_20_restart.log 2>&1
    restart_rc=$?
    documented=no
    case "${restart_rc}" in
    0 | 1) documented=yes ;;
    esac
    LOG_INFO "needs_restarting_rc=${restart_rc} documented=${documented} out=$(tr '\n' '|' </tmp/ft_upg_20_restart.log)"

    assert_eq "restart_rc=${restart_rc} documented=${documented}" \
        "restart_rc=${restart_rc} documented=yes" \
        "needs-restarting -r must answer 0 or 1; any other code means the upgrade completion check is broken (K04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_upg_20_restart.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
