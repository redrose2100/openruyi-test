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
# @Desc   : storage: badblocks surfaces I/O errors injected by the dm-error target
# @TC     : TC-FT-STO-27

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_storage_27_badblocks"
DM_NAME="oeft_err"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    DNF_INSTALL "device-mapper e2fsprogs" >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install device-mapper/e2fsprogs"; exit 1; }
    require_cmd dmsetup badblocks
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    dmsetup remove "${DM_NAME}" >/dev/null 2>&1
    dmsetup create "${DM_NAME}" --table "0 8192 error" >"${TEST_DIR}/create.log" 2>&1
    if [ $? -ne 0 ] || [ ! -b "/dev/mapper/${DM_NAME}" ]; then
        fixture_skip no_dm_error_target "dmsetup create error target failed: $(tr '\n' ' ' <"${TEST_DIR}/create.log")"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dev="/dev/mapper/${DM_NAME}"
    # -n 非破坏性写测；dm-error 对读写都返回 EIO，badblocks 必须把它记成坏块/报错。
    badblocks -n -b 512 -c 1 -o "${TEST_DIR}/bad.list" "${dev}" >"${TEST_DIR}/bad.out" 2>&1
    bad_rc=$?
    bad_count=$(wc -l <"${TEST_DIR}/bad.list" 2>/dev/null)
    detail=$(tr '\n' '|' <"${TEST_DIR}/bad.out" | head -c 400)
    LOG_INFO "badblocks rc=${bad_rc} bad_blocks=${bad_count:-0} output='${detail}'"
    detected="no"
    if [ "${bad_rc}" -ne 0 ] || [ "${bad_count:-0}" -gt 0 ]; then
        detected="yes"
    fi

    assert_eq "badblocks_reported_errors=${detected}" \
        "badblocks_reported_errors=yes" \
        "an error-returning block device must be reported by badblocks -n, not scanned as healthy"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    dmsetup remove "${DM_NAME}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
