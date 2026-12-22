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
# @Desc   : pkg-mgmt B04: dnf resolves a local rpm's Requires from the configured repository
# @TC     : TC-FT-PKG-23

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_23_local_rpm_pulls_repo_dep"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    # 依赖必须来自本发行版仓库，且当前未安装，才能证明 dnf 真的做了依赖解析。
    pick_repo_pkg zsh bc tree zip unzip || exit 1
    rpmbuild_tree || exit 1
    DEP_PKG=${PICK_PKG}
    cat >"${RPM_TOPDIR}/SPECS/oeft-needs-repo.spec" <<SPEC
Name:           oeft-needs-repo
Version:        1.0
Release:        1
Summary:        local rpm with a repository dependency
License:        MIT
BuildArch:      noarch
Requires:       ${DEP_PKG}

%description
Local rpm whose Requires must be resolved from the configured repository.

%install
mkdir -p %{buildroot}/opt/oeft/needs-repo
printf 'payload\n' > %{buildroot}/opt/oeft/needs-repo/file

%files
/opt/oeft/needs-repo/file
SPEC
    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-needs-repo.spec" || {
        LOG_ERROR "Precondition failed: cannot build oeft-needs-repo ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    }
    RPM_FILE=$(rpmbuild_find 'oeft-needs-repo-1.0-1*.rpm')
    if [ -z "${RPM_FILE}" ]; then
        LOG_ERROR "Precondition failed: oeft-needs-repo rpm not found"
        exit 1
    fi
    LOG_INFO "dependency under test: ${DEP_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_FILE}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    dep_q_rc=1
    rpm -q "${DEP_PKG}" >/dev/null 2>&1 && dep_q_rc=0
    app_q_rc=1
    rpm -q oeft-needs-repo >/dev/null 2>&1 && app_q_rc=0

    assert_eq "install=${install_rc} dep=${DEP_PKG} dep_rc=${dep_q_rc} app_rc=${app_q_rc}" \
        "install=0 dep=${DEP_PKG} dep_rc=0 app_rc=0" \
        "dnf install of a local rpm must pull its repository dependency ${DEP_PKG}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-needs-repo >/dev/null 2>&1
    rm -rf /opt/oeft/needs-repo
    dnf -y remove "${DEP_PKG}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
