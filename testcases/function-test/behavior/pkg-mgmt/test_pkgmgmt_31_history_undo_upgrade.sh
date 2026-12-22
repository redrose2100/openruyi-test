#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : pkg-mgmt B06: dnf history undo reverses an upgrade back to 1.0 with its payload
# @TC     : TC-FT-PKG-31

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_31_history_undo_upgrade"

function build_pair() {
    local version spec payload
    for version in 1.0 2.0; do
        spec="${RPM_TOPDIR}/SPECS/oeft-hist-${version}.spec"
        payload="v${version%%.*}"
        {
            printf 'Name: oeft-hist\nVersion: %s\nRelease: 1\nSummary: undo upgrade fixture\n' "${version}"
            printf 'License: MIT\nBuildArch: noarch\n\n%%description\nUndo upgrade fixture.\n\n%%install\n'
            printf 'mkdir -p %%{buildroot}/opt/oeft/hist\nprintf %s > %%{buildroot}/opt/oeft/hist/state\n\n%%files\n/opt/oeft/hist/state\n' "'${payload}\\n'"
        } >"${spec}"
        rpmbuild_run "${spec}" || return 1
    done
    RPM_V1=$(rpmbuild_find 'oeft-hist-1.0-1*.rpm')
    RPM_V2=$(rpmbuild_find 'oeft-hist-2.0-1*.rpm')
    [ -n "${RPM_V1}" ] && [ -n "${RPM_V2}" ]
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rpmbuild_tree || exit 1
    if ! build_pair; then
        LOG_ERROR "Precondition failed: cannot build fixtures ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_V1}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    dnf -y upgrade "${RPM_V2}" >"${TEST_DIR}/upgrade.log" 2>&1
    upgrade_rc=$?
    upgraded=$(rpm -q --qf '%{VERSION}' oeft-hist 2>/dev/null)
    dnf -y history undo last >"${TEST_DIR}/undo.log" 2>&1
    undo_rc=$?
    restored=$(rpm -q --qf '%{VERSION}' oeft-hist 2>/dev/null)
    content=$(head -n 1 /opt/oeft/hist/state 2>/dev/null)

    assert_eq "install=${install_rc} upgrade=${upgrade_rc} upgraded=${upgraded:-<none>} undo=${undo_rc} restored=${restored:-<none>} content=${content:-<missing>}" \
        "install=0 upgrade=0 upgraded=2.0 undo=0 restored=1.0 content=v1" \
        "history undo of the upgrade transaction must restore oeft-hist 1.0 and its v1 payload"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-hist >/dev/null 2>&1
    rm -rf /opt/oeft/hist
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
