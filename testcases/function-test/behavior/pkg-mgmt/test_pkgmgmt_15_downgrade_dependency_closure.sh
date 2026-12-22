#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   pkg-mgmt B03: after downgrading app+dep the dependency closure still holds
# @TC        :   TC-FT-PKG-15
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_15_downgrade_dependency_closure"

function write_spec() {
    local name=$1 version=$2 requires=$3
    local spec="${RPM_TOPDIR}/SPECS/${name}-${version}.spec"
    {
        printf 'Name: %s\nVersion: %s\nRelease: 1\nSummary: closure fixture\nLicense: MIT\nBuildArch: noarch\n' "${name}" "${version}"
        [ -n "${requires}" ] && printf 'Requires: %s\n' "${requires}"
        printf '\n%%description\nClosure fixture.\n\n%%install\nmkdir -p %%{buildroot}/opt/oeft/closure\n'
        printf 'printf %s > %%{buildroot}/opt/oeft/closure/%s\n\n%%files\n/opt/oeft/closure/%s\n' "'${name}-${version}\\n'" "${name}" "${name}"
    } >"${spec}"
    rpmbuild_run "${spec}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rpmbuild_tree || exit 1
    write_spec oeft-dep 1.0 "" || { LOG_ERROR "build oeft-dep 1.0 failed: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' ')"; exit 1; }
    write_spec oeft-dep 2.0 "" || { LOG_ERROR "build oeft-dep 2.0 failed: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' ')"; exit 1; }
    write_spec oeft-app 1.0 "oeft-dep >= 1.0" || { LOG_ERROR "build oeft-app 1.0 failed: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' ')"; exit 1; }
    write_spec oeft-app 2.0 "oeft-dep >= 2.0" || { LOG_ERROR "build oeft-app 2.0 failed: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' ')"; exit 1; }
    DEP1=$(rpmbuild_find 'oeft-dep-1.0-1*.rpm')
    DEP2=$(rpmbuild_find 'oeft-dep-2.0-1*.rpm')
    APP1=$(rpmbuild_find 'oeft-app-1.0-1*.rpm')
    APP2=$(rpmbuild_find 'oeft-app-2.0-1*.rpm')
    if [ -z "${DEP1}" ] || [ -z "${DEP2}" ] || [ -z "${APP1}" ] || [ -z "${APP2}" ]; then
        LOG_ERROR "Precondition failed: closure fixtures missing (dep1='${DEP1}' dep2='${DEP2}' app1='${APP1}' app2='${APP2}')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${DEP2}" "${APP2}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    dnf -y downgrade "${DEP1}" "${APP1}" >"${TEST_DIR}/downgrade.log" 2>&1
    downgrade_rc=$?
    dnf check --dependencies >"${TEST_DIR}/check.out" 2>&1
    check_rc=$?
    app_version=$(rpm -q --qf '%{VERSION}' oeft-app 2>/dev/null)
    dep_version=$(rpm -q --qf '%{VERSION}' oeft-dep 2>/dev/null)
    problems=$(tr '\n' '|' <"${TEST_DIR}/check.out")

    # B03：降级后 app 1.0 的 Requires（oeft-dep >= 1.0）仍被 dep 1.0 满足。
    assert_eq "install=${install_rc} downgrade=${downgrade_rc} app=${app_version:-<none>} dep=${dep_version:-<none>} check_rc=${check_rc} problems=${problems:-<none>}" \
        "install=0 downgrade=0 app=1.0 dep=1.0 check_rc=0 problems=<none>" \
        "downgrading oeft-app/oeft-dep together must leave no unresolved dependency"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-app oeft-dep >/dev/null 2>&1
    rm -rf /opt/oeft/closure
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
