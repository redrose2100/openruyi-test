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
# @Desc   : pkg-mgmt B06: dnf history info reports the package installed by the last transaction
# @TC     : TC-FT-PKG-34

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_pkgmgmt_34_history_info"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rpmbuild_tree || exit 1
    cat >"${RPM_TOPDIR}/SPECS/oeft-hist.spec" <<'SPEC'
Name:           oeft-hist
Version:        1.0
Release:        1
Summary:        history info fixture
License:        MIT
BuildArch:      noarch

%description
History info fixture.

%install
mkdir -p %{buildroot}/opt/oeft/hist
printf 'payload\n' > %{buildroot}/opt/oeft/hist/file

%files
/opt/oeft/hist/file
SPEC
    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-hist.spec" || {
        LOG_ERROR "Precondition failed: cannot build fixture ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    }
    RPM_FILE=$(rpmbuild_find 'oeft-hist-1.0-1*.rpm')
    if [ -z "${RPM_FILE}" ]; then
        LOG_ERROR "Precondition failed: rpm file not found"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 先制造一条可辨识的事务：用 dnf 装本地 rpm，history 里要能按包名查到。
    dnf -y install "${RPM_FILE}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    dnf history info last >"${TEST_DIR}/info.out" 2>&1
    info_rc=$?
    hits=$(grep -c 'oeft-hist' "${TEST_DIR}/info.out")
    action=$(grep -oE 'Install|Upgrade|Downgrade|Remove|Reinstall' "${TEST_DIR}/info.out" | head -n 1)
    LOG_INFO "history info hits=${hits} action='${action:-<none>}'"

    if [ "${install_rc}" -eq 0 ] && [ "${info_rc}" -eq 0 ] && [ "${hits}" -gt 0 ] && [ "${action}" = "Install" ]; then
        actual="history=reported action=Install"
    else
        actual="install=${install_rc} info=${info_rc} hits=${hits} action=${action:-<none>}"
    fi
    assert_eq "${actual}" "history=reported action=Install" \
        "dnf history info last must report oeft-hist as an Install transaction"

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
