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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: removing a locally built rpm deletes its files again
# @TC        :   TC-SMOKE-PKG-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/smoke_pkg_local_remove"
PKG_NAME="smoke-local-remove"
PAYLOAD="/usr/share/${PKG_NAME}/payload.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/rpmbuild/SPECS"
    rpm -e "${PKG_NAME}" >/dev/null 2>&1
    command -v rpmbuild >/dev/null 2>&1 || DNF_INSTALL "rpm-build"
    if ! command -v rpmbuild >/dev/null 2>&1; then
        LOG_ERROR "rpmbuild 不可用，无法在本地构建测试用 rpm 包。"
        exit 1
    fi
    cat >"${TEST_DIR}/rpmbuild/SPECS/${PKG_NAME}.spec" <<SPEC
Name: ${PKG_NAME}
Version: 1.0
Release: 1
Summary: openRuyi smoke test removable payload
License: MulanPSL-2.0
BuildArch: noarch

%description
Payload package removed again by the smoke test suite.

%install
mkdir -p %{buildroot}${PAYLOAD%/*}
printf 'smoke payload\n' > %{buildroot}${PAYLOAD}

%files
${PAYLOAD}
SPEC
    rpmbuild -bb --define "_topdir ${TEST_DIR}/rpmbuild" "${TEST_DIR}/rpmbuild/SPECS/${PKG_NAME}.spec" >"${TEST_DIR}/build.log" 2>&1
    build_rc=$?
    rpm_file=$(find "${TEST_DIR}/rpmbuild/RPMS" -name "${PKG_NAME}-1.0-1*.rpm" 2>/dev/null | head -n 1)
    if [ "${build_rc}" -ne 0 ] || [ -z "${rpm_file}" ]; then
        LOG_ERROR "本地 rpm 构建失败：rc=${build_rc} tail=$(tail -n 5 "${TEST_DIR}/build.log")"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpm -Uvh --nodeps --nosignature "${TEST_DIR}/rpmbuild/RPMS"/*/"${PKG_NAME}"-1.0-1*.rpm >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    installed_before=$(rpm -q "${PKG_NAME}" 2>/dev/null)
    rpm -e "${PKG_NAME}" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    installed_after=$(rpm -q "${PKG_NAME}" 2>&1)

    test "${install_rc}" -eq 0 && test "${installed_before}" != "" && test "${remove_rc}" -eq 0 &&
        test "${installed_after}" = "package ${PKG_NAME} is not installed" && test ! -e "${PAYLOAD}"
    CHECK_RESULT $? 0 0 "本地 rpm 应安装成功并在 rpm -e 后消失且删除载荷文件, 实际: install_rc=${install_rc} before='${installed_before}' remove_rc=${remove_rc} after='${installed_after}' payload_exists=$(test -e "${PAYLOAD}" && echo yes || echo no) remove_log='$(cat "${TEST_DIR}/remove.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e "${PKG_NAME}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}" "${PAYLOAD%/*}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
