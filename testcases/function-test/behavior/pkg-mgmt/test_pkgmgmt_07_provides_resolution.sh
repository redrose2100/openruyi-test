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
# @Desc      :   pkg-mgmt B01: an installed executable resolves to its owning package via provides
# @TC        :   TC-FT-PKG-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_pkgmgmt_07_provides_resolution"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    pick_repo_pkg zsh tree bc zip || exit 1
    LOG_INFO "package under test: ${PICK_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${PICK_PKG}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    # 取该包自己的一个可执行文件，provides 必须能反查回同一个包名。
    probe=$(rpm -ql "${PICK_PKG}" 2>/dev/null | while read -r path; do
        [ -f "${path}" ] && [ -x "${path}" ] && {
            printf '%s' "${path}"
            break
        }
    done)
    if [ -z "${probe}" ]; then
        LOG_ERROR "Precondition failed: ${PICK_PKG} ships no executable file, cannot probe provides"
        assert_eq "no-executable" "probe-available" "provides probe for ${PICK_PKG} (install_rc=${install_rc})"
        LOG_INFO "End to run test."
        return 0
    fi
    owner=$(rpm -q --whatprovides "${probe}" 2>/dev/null | head -n 1)
    # rpm 可能返回 name-version-release.arch，比较时按包名开头匹配。
    case "${owner}" in
    "${PICK_PKG}"-*) match="yes" ;;
    *) match="no" ;;
    esac
    assert_eq "${match}" "yes" "rpm -q --whatprovides ${probe} must resolve to ${PICK_PKG} (actual owner='${owner}')"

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
