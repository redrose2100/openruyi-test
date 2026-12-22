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
# @Desc   : pkg-mgmt B06: dnf history rollback undoes two install transactions at once
# @TC     : TC-FT-PKG-35

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_35_history_rollback_two_txns"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    pick_repo_pkg tree bc zip unzip zsh || exit 1
    PKG_A=${PICK_PKG}
    # 第二个包必须与第一个不同且未安装，才能形成两条独立事务。
    PKG_B=""
    available=$(dnf -q list --available tree bc zip unzip zsh 2>/dev/null |
        awk 'NR > 1 && NF >= 3 {print $1}' | cut -d. -f1 | sort -u)
    for cand in tree bc zip unzip zsh; do
        [ "${cand}" = "${PKG_A}" ] && continue
        rpm -q "${cand}" >/dev/null 2>&1 && continue
        if printf '%s\n' "${available}" | grep -qx -- "${cand}"; then
            PKG_B=${cand}
            break
        fi
    done
    if [ -z "${PKG_B}" ]; then
        LOG_ERROR "Precondition failed: need a second available package besides ${PKG_A}; repository candidates exhausted"
        exit 1
    fi
    # rollback 的目标是"两条安装事务之前"的状态，用安装前最新的 history id 定位。
    PRE_ID=$(dnf history list 2>/dev/null | grep -E '^[[:space:]]*[0-9]+' | head -n 1 | awk '{print $1}')
    if [ -z "${PRE_ID}" ]; then
        LOG_ERROR "Precondition failed: cannot parse the current history id"
        exit 1
    fi
    LOG_INFO "packages: ${PKG_A}, ${PKG_B}; rollback target id=${PRE_ID}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${PKG_A}" >"${TEST_DIR}/install_a.log" 2>&1
    a_rc=$?
    dnf -y install "${PKG_B}" >"${TEST_DIR}/install_b.log" 2>&1
    b_rc=$?
    both_installed="no"
    if rpm -q "${PKG_A}" >/dev/null 2>&1 && rpm -q "${PKG_B}" >/dev/null 2>&1; then
        both_installed="yes"
    fi

    dnf -y history rollback "${PRE_ID}" >"${TEST_DIR}/rollback.log" 2>&1
    rollback_rc=$?
    a_after=1
    rpm -q "${PKG_A}" >/dev/null 2>&1 && a_after=0
    b_after=1
    rpm -q "${PKG_B}" >/dev/null 2>&1 && b_after=0
    rolled_back="no"
    [ "${a_after}" -ne 0 ] && [ "${b_after}" -ne 0 ] && rolled_back="yes"

    assert_eq "install_a=${a_rc} install_b=${b_rc} both_installed=${both_installed} rollback=${rollback_rc} rolled_back=${rolled_back}" \
        "install_a=0 install_b=0 both_installed=yes rollback=0 rolled_back=yes" \
        "history rollback to the pre-install id must remove both packages installed after it"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    dnf -y remove "${PKG_A}" "${PKG_B}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
