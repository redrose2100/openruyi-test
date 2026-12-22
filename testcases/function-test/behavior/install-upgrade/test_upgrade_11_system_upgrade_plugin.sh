#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K03: the system-upgrade plugin is installed for a cross-release jump
# @TC     : TC-FT-UPG-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
PLUGIN=dnf-plugin-system-upgrade

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd rpm
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    version=$(rpm -q --qf '%{VERSION}-%{RELEASE}' "${PLUGIN}" 2>/dev/null)
    plugin_rc=$?
    installed=no
    [ "${plugin_rc}" -eq 0 ] && [ -n "${version}" ] && installed=yes
    LOG_INFO "plugin=${PLUGIN} rpm_q_rc=${plugin_rc} version='${version}' installed=${installed}"

    assert_eq "plugin_installed=${installed}" \
        "plugin_installed=yes" \
        "cross-release upgrade requires ${PLUGIN} in the base repository (K03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
