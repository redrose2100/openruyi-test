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
# @Desc      :   Smoke test: an rpm built locally installs and lays down its payload
# @TC        :   TC-SMOKE-PKG-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# rpmbuild 在 riscv64/qemu 上要几分钟，再加上 pre_test 可能装 rpm-build，
# 预算抬到 600s（原 315s 超时是 rpmbuild 正常耗时，不是死等）。
EXECUTE_T=600
TEST_DIR="/tmp/smoke_pkg_local_install"
PKG_NAME="smoke-local-install"
PAYLOAD="/usr/share/${PKG_NAME}/payload.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/rpmbuild/SPECS"
    rpm -e "${PKG_NAME}" >/dev/null 2>&1
    if ! command -v rpmbuild >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "rpm-build") || install_rc=$?
        LOG_WARN "rpmbuild 缺失, 尝试安装 rpm-build (DNF_INSTALL rc=${install_rc})"
    fi
    if ! command -v rpmbuild >/dev/null 2>&1; then
        LOG_ERROR "rpmbuild 不可用，无法在本地构建测试用 rpm 包。"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cat >"${TEST_DIR}/rpmbuild/SPECS/${PKG_NAME}.spec" <<SPEC
Name: ${PKG_NAME}
Version: 1.0
Release: 1
Summary: openRuyi smoke test payload
License: MulanPSL-2.0
BuildArch: noarch

%description
Payload package built locally by the smoke test suite.

%install
mkdir -p %{buildroot}${PAYLOAD%/*}
printf 'smoke payload\n' > %{buildroot}${PAYLOAD}

%files
${PAYLOAD}
SPEC
    # 纯本地构建，无网络动作；限时只是给"卡死"一个可区分的失败点。
    timeout 300 rpmbuild -bb --define "_topdir ${TEST_DIR}/rpmbuild" "${TEST_DIR}/rpmbuild/SPECS/${PKG_NAME}.spec" >"${TEST_DIR}/build.log" 2>&1
    build_rc=$?
    rpm_file=$(find "${TEST_DIR}/rpmbuild/RPMS" -name "${PKG_NAME}-1.0-1*.rpm" 2>/dev/null | head -n 1)

    test "${build_rc}" -eq 0 && test -n "${rpm_file}" && timeout 120 rpm -Uvh --nodeps --nosignature "${rpm_file}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    installed_name=$(rpm -q "${PKG_NAME}" 2>/dev/null)
    payload=$(cat "${PAYLOAD}" 2>/dev/null)

    # rpm -q 对 noarch 包输出 <name>-<ver>-<rel>.noarch，NEVRA 只比前缀
    case "${installed_name}" in
        "${PKG_NAME}-1.0-1"|"${PKG_NAME}-1.0-1."*) nevra_rc=0 ;;
        *) nevra_rc=1 ;;
    esac
    case_rc=0
    test "${build_rc}" -eq 0 || case_rc=1
    test -n "${rpm_file}" || case_rc=1
    test "${install_rc}" -eq 0 || case_rc=1
    test "${payload}" = "smoke payload" || case_rc=1
    test "${nevra_rc}" -eq 0 || case_rc=1
    CHECK_RESULT "${case_rc}" 0 0 "本地 rpm 应构建成功并安装出 ${PAYLOAD}, 实际: build_rc=${build_rc} file='${rpm_file}' install_rc=${install_rc} installed='${installed_name}' nevra_rc=${nevra_rc} payload='${payload}' build_tail='$(tail -n 3 "${TEST_DIR}/build.log" | tr '\n' '|')' install_log='$(cat "${TEST_DIR}/install.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e "${PKG_NAME}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}" "${PAYLOAD%/*}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
