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
# @Desc      :   pkg-mgmt B01: every path in rpm -ql exists after install
# @TC        :   TC-FT-PKG-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_pkgmgmt_02_install_file_list_present"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    pick_repo_pkg tree bc zip unzip zsh || exit 1
    LOG_INFO "package under test: ${PICK_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${PICK_PKG}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    rpm -ql "${PICK_PKG}" >"${TEST_DIR}/files.list" 2>"${TEST_DIR}/files.err"
    list_rc=$?
    file_count=$(wc -l <"${TEST_DIR}/files.list")

    # 安装失败时没有任何路径可校验，先把失败原因留在证据里。
    if [ "${install_rc}" -ne 0 ] || [ "${list_rc}" -ne 0 ]; then
        LOG_ERROR "install/list failed: install_rc=${install_rc} rpm-ql_rc=${list_rc} log=$(tr '\n' ' ' <"${TEST_DIR}/install.log" | tail -c 400)"
    fi

    missing=$(while read -r path; do
        [ -z "${path}" ] && continue
        [ -e "${path}" ] || printf '%s ' "${path}"
    done <"${TEST_DIR}/files.list")

    # 期望：文件清单非空，且清单里的每个路径都真的落盘（missing 为空）。
    count_state="zero"
    [ "${file_count}" -gt 0 ] && count_state="nonzero"
    if [ "${count_state}" = "nonzero" ] && [ -z "${missing}" ]; then
        actual="count=nonzero missing=<none>"
    else
        actual="count=${count_state} missing=${missing:-<none>}"
    fi
    assert_eq "${actual}" "count=nonzero missing=<none>" \
        "installed ${PICK_PKG} must own a non-empty file list and every listed path must exist"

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
