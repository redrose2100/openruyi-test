#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K02: an install plan for an installed package keeps the rpmdb unchanged
# @TC     : TC-FT-UPG-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=240
TEST_PKG=bash

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    require_pkg "${TEST_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before=$(rpm -qa 2>/dev/null | sort | sha256sum | awk '{print $1}')
    dnf -y install --assumeno "${TEST_PKG}" >/tmp/ft_upg_07_plan.log 2>&1
    plan_rc=$?
    after=$(rpm -qa 2>/dev/null | sort | sha256sum | awk '{print $1}')
    unchanged=no
    [ "${before}" = "${after}" ] && unchanged=yes
    LOG_INFO "plan_rc=${plan_rc} rpmdb_before=${before} rpmdb_after=${after} unchanged=${unchanged}"

    assert_eq "rpmdb_unchanged=${unchanged}" \
        "rpmdb_unchanged=yes" \
        "an --assumeno install plan must not change the installed package set (K02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_upg_07_plan.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
