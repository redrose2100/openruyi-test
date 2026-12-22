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
# @Desc   : storage: e2fsck reports a freshly made ext4 as clean
# @TC     : TC-FT-STO-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_storage_15_fsck_clean"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mkfs.ext4 e2fsck losetup truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_disk 64M fsck || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
    if ! loop_dev "${TMP_DISK_PATH}"; then
        fixture_skip no_loop_device "losetup -f on ${TMP_DISK_PATH} returned no block device"
    fi
    mkfs.ext4 -q -F "${LOOP_DEV}" >"${TEST_DIR}/mkfs.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "Precondition failed: mkfs.ext4 ${LOOP_DEV}: $(tail -n 5 "${TEST_DIR}/mkfs.log" | tr '\n' ' ')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # -f 强制检查（否则干净 fs 会直接跳过，等于没测），-n 只读不修。
    e2fsck -fn "${LOOP_DEV}" >"${TEST_DIR}/fsck.out" 2>&1
    fsck_rc=$?
    detail=$(tr '\n' '|' <"${TEST_DIR}/fsck.out")
    LOG_INFO "e2fsck -fn rc=${fsck_rc} output='${detail}'"

    # e2fsck 的 0 = 无错误；1 = 已修正；2/4/8 = 需人工/致命错误。
    assert_eq "fsck_rc=${fsck_rc}" \
        "fsck_rc=0" \
        "a freshly mkfs.ext4 filesystem must pass e2fsck -fn with rc=0"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
