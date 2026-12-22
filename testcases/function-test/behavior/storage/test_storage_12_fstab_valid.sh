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
# @Desc   : storage: the shipped /etc/fstab itself parses cleanly (positive control for the bad-entry case)
# @TC     : TC-FT-STO-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_storage_12_fstab_valid"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mount
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ ! -s /etc/fstab ]; then
        LOG_ERROR "Precondition failed: /etc/fstab is missing or empty (expected a distribution fstab)"
        exit 1
    fi
    cp -f /etc/fstab "${TEST_DIR}/fstab.copy"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mount --fake -a -T "${TEST_DIR}/fstab.copy" >"${TEST_DIR}/mount.out" 2>&1
    mount_rc=$?
    detail=$(tr '\n' '|' <"${TEST_DIR}/mount.out")
    entries=$(grep -vcE '^[[:space:]]*(#|$)' "${TEST_DIR}/fstab.copy")
    LOG_INFO "entries=${entries} mount --fake rc=${mount_rc} output='${detail}'"
    state="rejected"
    [ "${mount_rc}" -eq 0 ] && state="accepted"

    # 正对照：同一套解析逻辑对发行版自带 fstab 必须通过，否则 11 的"拒绝"没有判别力。
    entry_state="empty"
    [ "${entries}" -gt 0 ] && entry_state="non-empty"
    assert_eq "entries=${entry_state} shipped_fstab=${state}" \
        "entries=non-empty shipped_fstab=accepted" \
        "mount -a --fake must accept the distribution /etc/fstab as shipped"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
