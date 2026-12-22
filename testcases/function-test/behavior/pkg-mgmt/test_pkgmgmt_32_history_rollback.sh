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
# @Desc   : pkg-mgmt B06: dnf history rollback to the v1 transaction restores files and version
# @TC     : TC-FT-PKG-32

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_32_history_rollback"

function build_pair() {
    local version spec
    for version in 1.0 2.0; do
        spec="${RPM_TOPDIR}/SPECS/oeft-hist-${version}.spec"
        {
            printf 'Name: oeft-hist\nVersion: %s\nRelease: 1\nSummary: rollback fixture\n' "${version}"
            printf 'License: MIT\nBuildArch: noarch\n\n%%description\nRollback fixture.\n\n%%install\n'
            printf 'mkdir -p %%{buildroot}/opt/oeft/hist\nprintf %s > %%{buildroot}/opt/oeft/hist/%s\n\n%%files\n/opt/oeft/hist/%s\n' \
                "'${version}\\n'" "file-${version}" "file-${version}"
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
    txn_id=$(dnf history list 2>/dev/null | grep -E '^[[:space:]]*[0-9]+' | head -n 1 | awk '{print $1}')
    LOG_INFO "v1 transaction id: ${txn_id:-<none>}"
    dnf -y upgrade "${RPM_V2}" >"${TEST_DIR}/upgrade.log" 2>&1
    upgrade_rc=$?
    upgraded=$(rpm -q --qf '%{VERSION}' oeft-hist 2>/dev/null)

    if [ -z "${txn_id}" ]; then
        LOG_ERROR "Precondition failed: cannot parse a transaction id from dnf history list"
        assert_eq "txn_id=missing" "txn_id=present" "history rollback needs a transaction id"
        LOG_INFO "End to run test."
        return 0
    fi

    dnf -y history rollback "${txn_id}" >"${TEST_DIR}/rollback.log" 2>&1
    rollback_rc=$?
    restored=$(rpm -q --qf '%{VERSION}' oeft-hist 2>/dev/null)
    new_file="present"
    [ -e /opt/oeft/hist/file-2.0 ] || new_file="gone"
    old_file="missing"
    [ -e /opt/oeft/hist/file-1.0 ] && old_file="present"

    assert_eq "install=${install_rc} upgrade=${upgrade_rc} upgraded=${upgraded:-<none>} rollback=${rollback_rc} restored=${restored:-<none>} old=${old_file} new=${new_file}" \
        "install=0 upgrade=0 upgraded=2.0 rollback=0 restored=1.0 old=present new=gone" \
        "history rollback to the v1 transaction must undo the upgrade including its file set"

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
