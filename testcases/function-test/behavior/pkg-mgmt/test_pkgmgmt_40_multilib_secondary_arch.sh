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
# @Desc   : pkg-mgmt B01: x86_64 multilib installs i686 and x86_64 of the same package side by side
# @TC     : TC-FT-PKG-40

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_40_multilib_secondary_arch"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm uname
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    native=$(uname -m)
    # 只有 x86_64 提供 i686 多库；其他架构上"第二架构"在本环境不可能构造。
    if [ "${native}" != "x86_64" ]; then
        fixture_skip no_secondary_arch "native=${native} required=x86_64"
    fi
    if ! rpm -q glibc >/dev/null 2>&1; then
        LOG_ERROR "Precondition failed: glibc is not installed (expected rpm -q glibc success, actual non-zero)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 同名的 glibc.i686 与 glibc.x86_64 必须能并存，这是多库契约的核心。
    dnf -y install glibc.i686 >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    archs=$(rpm -q --qf '%{ARCH}\n' glibc 2>/dev/null | sort -u | tr '\n' ' ')
    has_64="no"
    has_32="no"
    case "${archs}" in *x86_64*) has_64="yes" ;; esac
    case "${archs}" in *i686*) has_32="yes" ;; esac
    detail=$(grep -iE 'error|conflict' "${TEST_DIR}/install.log" | head -n 2 | tr '\n' '|')
    LOG_INFO "dnf evidence: ${detail:-<none>}"

    assert_eq "install=${install_rc} x86_64=${has_64} i686=${has_32} archs=${archs:-<none>}" \
        "install=0 x86_64=yes i686=yes archs=i686 x86_64 " \
        "glibc must be installed for both x86_64 and i686 after adding the multilib package"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 只卸 i686 这一份，避免把系统 glibc 主架构一起删掉。
    dnf -y remove glibc.i686 >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
