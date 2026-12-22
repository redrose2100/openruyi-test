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
# @Desc   : storage: the device-mapper zero target reads back all zeros
# @TC     : TC-FT-STO-24

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_storage_24_dm_zero"
DM_NAME="oeft_zero"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    DNF_INSTALL "device-mapper e2fsprogs" >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install device-mapper"; exit 1; }
    require_cmd dmsetup dd cmp truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    dmsetup remove "${DM_NAME}" >/dev/null 2>&1
    truncate -s 4096 "${TEST_DIR}/zeros"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dmsetup create "${DM_NAME}" --table "0 4096 zero" >"${TEST_DIR}/create.log" 2>&1
    create_rc=$?
    dm_dev="/dev/mapper/${DM_NAME}"
    if [ "${create_rc}" -ne 0 ] || [ ! -b "${dm_dev}" ]; then
        fixture_skip no_dm_zero_target "dmsetup create zero rc=${create_rc} log=$(tr '\n' ' ' <"${TEST_DIR}/create.log")"
    fi
    dd if="${dm_dev}" of="${TEST_DIR}/read.bin" bs=512 count=8 status=none 2>"${TEST_DIR}/dd.err"
    dd_rc=$?
    cmp -s "${TEST_DIR}/read.bin" "${TEST_DIR}/zeros"
    cmp_rc=$?
    LOG_INFO "dd rc=${dd_rc} cmp rc=${cmp_rc} bytes=$(stat -c '%s' "${TEST_DIR}/read.bin" 2>/dev/null)"

    zero_state="dirty"
    [ "${cmp_rc}" -eq 0 ] && zero_state="zeros"
    assert_eq "dd=${dd_rc} content=${zero_state}" \
        "dd=0 content=zeros" \
        "dm-zero must return 4096 zero bytes for a 4096-sector read"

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
