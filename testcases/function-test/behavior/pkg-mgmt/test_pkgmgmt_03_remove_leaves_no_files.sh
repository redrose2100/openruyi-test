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
# @Desc      :   pkg-mgmt B01: dnf remove leaves no non-directory file behind
# @TC        :   TC-FT-PKG-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_pkgmgmt_03_remove_leaves_no_files"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    pick_repo_pkg bc zip unzip tree zsh || exit 1
    LOG_INFO "package under test: ${PICK_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if ! dnf -y install "${PICK_PKG}" >"${TEST_DIR}/install.log" 2>&1; then
        LOG_ERROR "dnf install ${PICK_PKG} failed, cannot check leftovers: $(tail -n 5 "${TEST_DIR}/install.log" | tr '\n' ' ')"
        assert_eq "install-failed" "install-ok" "precondition for leftover check: ${PICK_PKG} must install"
        LOG_INFO "End to run test."
        return 0
    fi
    rpm -ql "${PICK_PKG}" >"${TEST_DIR}/files.list" 2>&1

    dnf -y remove "${PICK_PKG}" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    LOG_INFO "dnf remove rc=${remove_rc}"

    leftover=$(while read -r path; do
        [ -z "${path}" ] && continue
        # 目录会被其他包共用，残留目录不算"文件残留"；只关心普通文件/链接/设备节点。
        [ -d "${path}" ] && continue
        [ -e "${path}" ] && printf '%s ' "${path}"
    done <"${TEST_DIR}/files.list")

    assert_eq "${leftover:-<none>}" "<none>" "after dnf remove ${PICK_PKG} no package file may remain (remove_rc=${remove_rc})"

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
