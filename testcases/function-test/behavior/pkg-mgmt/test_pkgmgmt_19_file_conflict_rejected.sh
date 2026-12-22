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
# @Desc      :   pkg-mgmt B04: file conflict between two packages is refused, owner unchanged
# @TC        :   TC-FT-PKG-19
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_19_file_conflict_rejected"

function write_spec() {
    local name=$1
    local spec="${RPM_TOPDIR}/SPECS/${name}.spec"
    cat >"${spec}" <<SPEC
Name:           ${name}
Version:        1.0
Release:        1
Summary:        file conflict fixture ${name}
License:        MIT
BuildArch:      noarch

%description
Owns the same path as the sibling fixture to provoke a file conflict.

%install
mkdir -p %{buildroot}/opt/oeft/conflict
printf '${name}\n' > %{buildroot}/opt/oeft/conflict/shared.txt

%files
/opt/oeft/conflict/shared.txt
SPEC
    rpmbuild_run "${spec}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rpmbuild_tree || exit 1
    write_spec oeft-conf-a || { LOG_ERROR "build oeft-conf-a failed: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' ')"; exit 1; }
    write_spec oeft-conf-b || { LOG_ERROR "build oeft-conf-b failed: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' ')"; exit 1; }
    RPM_A=$(rpmbuild_find 'oeft-conf-a-1.0-1*.rpm')
    RPM_B=$(rpmbuild_find 'oeft-conf-b-1.0-1*.rpm')
    if [ -z "${RPM_A}" ] || [ -z "${RPM_B}" ]; then
        LOG_ERROR "Precondition failed: conflict fixtures missing (a='${RPM_A}' b='${RPM_B}')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_A}" >"${TEST_DIR}/install_a.log" 2>&1
    install_a_rc=$?
    dnf -y install "${RPM_B}" >"${TEST_DIR}/install_b.log" 2>&1
    install_b_rc=$?
    owner=$(rpm -q --qf '%{NAME}' --whatprovides /opt/oeft/conflict/shared.txt 2>/dev/null | head -n 1)
    content=$(head -n 1 /opt/oeft/conflict/shared.txt 2>/dev/null)
    detail=$(grep -iE 'conflict|file .* already exists' "${TEST_DIR}/install_b.log" | head -n 2 | tr '\n' '|')
    LOG_INFO "dnf conflict evidence: ${detail:-<none>}"
    b_state="ok"
    [ "${install_b_rc}" -ne 0 ] && b_state="refused"

    # 契约：第二个包必须被拒（非零），且文件归属仍是第一个包。
    assert_eq "install_a=${install_a_rc} install_b=${b_state} owner=${owner:-<none>} content=${content:-<missing>}" \
        "install_a=0 install_b=refused owner=oeft-conf-a content=oeft-conf-a" \
        "installing two rpms that own /opt/oeft/conflict/shared.txt must fail on the second one"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-conf-b oeft-conf-a >/dev/null 2>&1
    rm -rf /opt/oeft/conflict
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
