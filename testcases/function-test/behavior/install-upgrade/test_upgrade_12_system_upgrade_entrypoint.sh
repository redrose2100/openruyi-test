#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K03: `dnf system-upgrade` entrypoint works without starting a real upgrade
# @TC     : TC-FT-UPG-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf system-upgrade --help >/tmp/ft_upg_12_help.log 2>&1
    help_rc=$?
    help_lines=$(grep -cE 'system-upgrade' /tmp/ft_upg_12_help.log 2>/dev/null)
    LOG_INFO "help_rc=${help_rc} help_lines=${help_lines} first='$(head -n 1 /tmp/ft_upg_12_help.log)'"

    assert_eq "help_rc=${help_rc}" \
        "help_rc=0" \
        "the system-upgrade plugin must load and expose its help; no download or reboot is started (K03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_upg_12_help.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
