#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K02: the enabled repo set is non-empty and usable
# @TC     : TC-FT-UPG-03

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

    dnf -q repolist --enabled >/tmp/ft_upg_03_repolist.log 2>&1
    repolist_rc=$?
    repo_count=$(grep -cE '^[^[:space:]].*[[:space:]]+[0-9,]+$' /tmp/ft_upg_03_repolist.log 2>/dev/null)
    usable=no
    [ "${repolist_rc}" -eq 0 ] && [ "${repo_count}" -ge 1 ] && usable=yes
    LOG_INFO "repolist_rc=${repolist_rc} repo_lines=${repo_count}"

    assert_eq "repolist_rc=${repolist_rc} enabled_repos=${repo_count} usable=${usable}" \
        "repolist_rc=0 enabled_repos=${repo_count} usable=yes" \
        "at least one enabled repository must be listed for install/upgrade (K02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_upg_03_repolist.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
