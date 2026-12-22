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
# @Desc   : pkg-mgmt B01: installed package architecture is the native arch or noarch
# @TC     : TC-FT-PKG-39

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_pkgmgmt_39_arch_matches_system"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm uname
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    pick_repo_pkg tree bc zip unzip || exit 1
    LOG_INFO "package under test: ${PICK_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${PICK_PKG}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    native=$(uname -m)
    arch=$(rpm -q --qf '%{ARCH}' "${PICK_PKG}" 2>/dev/null)
    LOG_INFO "native=${native} installed_arch=${arch:-<none>}"

    # 装上的架构只能是本机架构或 noarch；混入其他架构说明仓库/解析把错误产物给了这台机。
    case "${arch}" in
    "${native}" | noarch) verdict="compatible" ;;
    *) verdict="incompatible" ;;
    esac

    assert_eq "install=${install_rc} native=${native} arch=${arch:-<none>} verdict=${verdict}" \
        "install=0 native=${native} arch=${arch:-<none>} verdict=compatible" \
        "rpm -q --qf %{ARCH} of ${PICK_PKG} must be ${native} or noarch"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    dnf -y remove "${PICK_PKG}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
