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
# @Desc      :   pkg-mgmt B02/A02: %config(noreplace) keeps local edits across upgrade
# @TC        :   TC-FT-PKG-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_11_upgrade_config_noreplace"
CONF="/etc/oeft/upg.conf"

function build_pair() {
    cat >"${RPM_TOPDIR}/SPECS/oeft-upg1.spec" <<'SPEC'
Name:           oeft-upg
Version:        1.0
Release:        1
Summary:        openruyi config fixture v1
License:        MIT
BuildArch:      noarch

%description
Config fixture v1.

%install
mkdir -p %{buildroot}/etc/oeft
printf 'default=1\n' > %{buildroot}/etc/oeft/upg.conf

%files
%config(noreplace) /etc/oeft/upg.conf
SPEC
    cat >"${RPM_TOPDIR}/SPECS/oeft-upg2.spec" <<'SPEC'
Name:           oeft-upg
Version:        2.0
Release:        1
Summary:        openruyi config fixture v2
License:        MIT
BuildArch:      noarch

%description
Config fixture v2.

%install
mkdir -p %{buildroot}/etc/oeft
printf 'default=2\n' > %{buildroot}/etc/oeft/upg.conf

%files
%config(noreplace) /etc/oeft/upg.conf
SPEC
    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-upg1.spec" || return 1
    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-upg2.spec" || return 1
    RPM_V1=$(rpmbuild_find 'oeft-upg-1.0-1*.rpm')
    RPM_V2=$(rpmbuild_find 'oeft-upg-2.0-1*.rpm')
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
        LOG_ERROR "Precondition failed: cannot build oeft-upg config fixtures ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_V1}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    # 用户修改：追加一行本地配置。noreplace 语义下升级必须保留这份修改。
    printf 'local_edit=keep_me\n' >>"${CONF}"
    edit_rc=$?

    dnf -y upgrade "${RPM_V2}" >"${TEST_DIR}/upgrade.log" 2>&1
    upgrade_rc=$?
    marker="missing"
    grep -Fq 'local_edit=keep_me' "${CONF}" 2>/dev/null && marker="present"
    rpmnew="missing"
    [ -e "${CONF}.rpmnew" ] && rpmnew="present"
    current=$(tr '\n' '|' <"${CONF}" 2>/dev/null)

    # 本地修改保留 + 新默认值以 .rpmnew 落盘，两件事一起证明 noreplace 生效。
    assert_eq "install=${install_rc} edit=${edit_rc} upgrade=${upgrade_rc} marker=${marker} rpmnew=${rpmnew} conf=${current:-<missing>}" \
        "install=0 edit=0 upgrade=0 marker=present rpmnew=present conf=default=1|local_edit=keep_me|" \
        "upgrade must keep /etc/oeft/upg.conf edits and ship the new default as .rpmnew"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-upg >/dev/null 2>&1
    rm -rf /etc/oeft
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
