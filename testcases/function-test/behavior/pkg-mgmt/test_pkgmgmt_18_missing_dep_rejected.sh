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
# @Desc      :   pkg-mgmt B04: dnf refuses a local rpm whose Requires cannot be satisfied
# @TC        :   TC-FT-PKG-18
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_18_missing_dep_rejected"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rpmbuild_tree || exit 1
    cat >"${RPM_TOPDIR}/SPECS/oeft-baddep.spec" <<'SPEC'
Name:           oeft-baddep
Version:        1.0
Release:        1
Summary:        unsatisfiable dependency fixture
License:        MIT
BuildArch:      noarch
Requires:       oeft-nonexistent-dependency >= 1.0

%description
Unsatisfiable dependency fixture.

%install
mkdir -p %{buildroot}/opt/oeft/baddep
printf 'payload\n' > %{buildroot}/opt/oeft/baddep/file

%files
/opt/oeft/baddep/file
SPEC
    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-baddep.spec" || {
        LOG_ERROR "Precondition failed: cannot build oeft-baddep ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    }
    RPM_FILE=$(rpmbuild_find 'oeft-baddep-1.0-1*.rpm')
    if [ -z "${RPM_FILE}" ]; then
        LOG_ERROR "Precondition failed: oeft-baddep rpm not found"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # dnf 必须以非零退出并保持系统未安装该包，不能"提示缺依赖但 rc=0"。
    dnf -y install "${RPM_FILE}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    rpm -q oeft-baddep >/dev/null 2>&1
    q_rc=$?
    detail=$(grep -iE 'nothing provides|conflicting requests|error' "${TEST_DIR}/install.log" | head -n 3 | tr '\n' '|')
    LOG_INFO "dnf refusal evidence: ${detail:-<none>}"
    install_state="ok"
    [ "${install_rc}" -ne 0 ] && install_state="refused"
    rpm_state="absent"
    [ "${q_rc}" -eq 0 ] && rpm_state="present"

    assert_eq "install=${install_state} package=${rpm_state}" \
        "install=refused package=absent" \
        "dnf install must fail and install nothing when Requires oeft-nonexistent-dependency is unavailable"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-baddep >/dev/null 2>&1
    rm -rf /opt/oeft/baddep
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
