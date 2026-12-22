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
# @Desc      :   pkg-mgmt B01: erase runs %post, %preun and %postun in order
# @TC        :   TC-FT-PKG-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_06_scriptlet_order"
STATE_DIR="/opt/oeft/state"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}" "${STATE_DIR}"
    mkdir -p "${TEST_DIR}"

    if ! rpmbuild_tree; then
        LOG_ERROR "Precondition failed: cannot create rpmbuild topdir"
        exit 1
    fi
    mkdir -p "${STATE_DIR}"

    cat >"${RPM_TOPDIR}/SPECS/oeft-scr.spec" <<'SPEC'
Name:           oeft-scr
Version:        1.0
Release:        1
Summary:        openruyi function-test scriptlet fixture
License:        MIT
BuildArch:      noarch

%description
Scriptlet ordering fixture for function-test pkg-mgmt.

%install
mkdir -p %{buildroot}/opt/oeft/scr
printf 'scriptlet fixture\n' > %{buildroot}/opt/oeft/scr/payload

%post
mkdir -p /opt/oeft/state
printf 'post\n' >> /opt/oeft/state/scriptlets.log

%preun
printf 'preun\n' >> /opt/oeft/state/scriptlets.log

%postun
printf 'postun\n' >> /opt/oeft/state/scriptlets.log

%files
/opt/oeft/scr
SPEC

    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-scr.spec"
    if [ "${RPMBUILD_RC}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: rpmbuild rc=${RPMBUILD_RC}: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' ')"
        exit 1
    fi
    RPM_FILE=$(rpmbuild_find 'oeft-scr-1.0-1*.rpm')
    if [ -z "${RPM_FILE}" ]; then
        LOG_ERROR "Precondition failed: oeft-scr rpm not found under ${RPM_TOPDIR}/RPMS"
        exit 1
    fi
    LOG_INFO "built fixture: ${RPM_FILE}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpm -Uvh --nodeps "${RPM_FILE}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    LOG_INFO "rpm -Uvh rc=${install_rc}: $(tail -n 3 "${TEST_DIR}/install.log" | tr '\n' ' ')"

    rpm -e oeft-scr >"${TEST_DIR}/erase.log" 2>&1
    erase_rc=$?
    LOG_INFO "rpm -e rc=${erase_rc}: $(tail -n 3 "${TEST_DIR}/erase.log" | tr '\n' ' ')"

    order=""
    if [ -r "${STATE_DIR}/scriptlets.log" ]; then
        order=$(tr '\n' ',' <"${STATE_DIR}/scriptlets.log")
    fi

    # 顺序是契约的一部分：preun 必须发生在 postun 之前，post 只在安装时执行一次。
    assert_eq "install=${install_rc} erase=${erase_rc} order=${order:-<empty>}" \
        "install=0 erase=0 order=post,preun,postun," \
        "scriptlet order for oeft-scr (install rc : erase rc : %post,%preun,%postun)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-scr >/dev/null 2>&1
    rm -rf "${STATE_DIR}"
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
