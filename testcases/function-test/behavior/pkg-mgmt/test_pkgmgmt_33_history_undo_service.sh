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
# @Desc   : pkg-mgmt B06: history undo removes the unit file and stops the service it started
# @TC     : TC-FT-PKG-33

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_33_history_undo_service"
UNIT="oeft-hist.service"
UNIT_PATH="/usr/lib/systemd/system/${UNIT}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm systemctl
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rpmbuild_tree || exit 1
    cat >"${RPM_TOPDIR}/SPECS/oeft-svc.spec" <<'SPEC'
Name:           oeft-svc
Version:        1.0
Release:        1
Summary:        history undo service fixture
License:        MIT
BuildArch:      noarch

%description
Installs a long-running unit so history undo can be checked against service state.

%install
mkdir -p %{buildroot}/usr/lib/systemd/system
cat > %{buildroot}/usr/lib/systemd/system/oeft-hist.service <<'UNITFILE'
[Unit]
Description=openruyi history undo fixture
[Service]
ExecStart=/usr/bin/sleep 600
[Install]
WantedBy=multi-user.target
UNITFILE

%files
/usr/lib/systemd/system/oeft-hist.service
SPEC
    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-svc.spec" || {
        LOG_ERROR "Precondition failed: cannot build oeft-svc ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    }
    RPM_FILE=$(rpmbuild_find 'oeft-svc-1.0-1*.rpm')
    if [ -z "${RPM_FILE}" ]; then
        LOG_ERROR "Precondition failed: oeft-svc rpm not found"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_FILE}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    systemctl daemon-reload >"${TEST_DIR}/reload.log" 2>&1
    systemctl enable --now "${UNIT}" >"${TEST_DIR}/enable.log" 2>&1
    enable_rc=$?
    active_before="inactive"
    systemctl is-active --quiet "${UNIT}" && active_before="active"

    dnf -y history undo last >"${TEST_DIR}/undo.log" 2>&1
    undo_rc=$?
    systemctl daemon-reload >/dev/null 2>&1
    active_after="inactive"
    systemctl is-active --quiet "${UNIT}" && active_after="active"
    file_after="present"
    [ -e "${UNIT_PATH}" ] || file_after="absent"
    enabled_after="enabled"
    systemctl is-enabled --quiet "${UNIT}" 2>/dev/null || enabled_after="disabled"

    assert_eq "install=${install_rc} enable=${enable_rc} before=${active_before} undo=${undo_rc} active=${active_after} unit_file=${file_after} enabled=${enabled_after}" \
        "install=0 enable=0 before=active undo=0 active=inactive unit_file=absent enabled=disabled" \
        "history undo of the oeft-svc install must remove the unit and leave the service inactive"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -rf /usr/lib/systemd/system/"${UNIT}" /etc/systemd/system/multi-user.target.wants/"${UNIT}"
    rpm -e oeft-svc >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
