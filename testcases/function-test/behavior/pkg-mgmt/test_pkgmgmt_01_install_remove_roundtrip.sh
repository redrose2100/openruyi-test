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
# @Desc      :   pkg-mgmt B01: dnf install then dnf remove leaves the package absent
# @TC        :   TC-FT-PKG-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_pkgmgmt_01_install_remove_roundtrip"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    # 从本发行版仓库挑一个未安装的小包；挑不到属仓库内容缺失，判红。
    pick_repo_pkg zsh tree bc zip unzip || exit 1
    LOG_INFO "package under test: ${PICK_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${PICK_PKG}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    LOG_INFO "dnf install ${PICK_PKG} rc=${install_rc}: $(tail -n 3 "${TEST_DIR}/install.log" | tr '\n' ' ')"

    dnf -y remove "${PICK_PKG}" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    LOG_INFO "dnf remove ${PICK_PKG} rc=${remove_rc}: $(tail -n 3 "${TEST_DIR}/remove.log" | tr '\n' ' ')"

    rpm -q "${PICK_PKG}" >"${TEST_DIR}/q.out" 2>&1
    q_rc=$?
    # 期望：装成功(0) + 卸成功(0) + rpm -q 查不到(非 0)
    if [ "${q_rc}" -eq 0 ]; then
        state="present"
    else
        state="absent"
    fi
    actual="${install_rc}:${remove_rc}:${state}"
    assert_eq "${actual}" "0:0:absent" "dnf install/remove roundtrip for ${PICK_PKG} (install_rc:remove_rc:rpm-q state)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 用例中途失败时包可能还装着；post_test 兜底卸掉，避免污染后续用例。
    dnf -y remove "${PICK_PKG}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
