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
# @Desc   : storage: e2fsck -fy restores a superblock from backup and leaves the fs clean
# @TC     : TC-FT-STO-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_storage_17_fsck_repair"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mkfs.ext4 e2fsck losetup dd truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_disk 64M repair || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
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

    dd if=/dev/zero of="${LOOP_DEV}" bs=1024 seek=1 count=2 conv=notrunc >/dev/null 2>&1
    # 先证明坏了，再修：否则"修好"可能只是原 fs 本来就干净。
    e2fsck -fn "${LOOP_DEV}" >"${TEST_DIR}/before.out" 2>&1
    before_rc=$?
    e2fsck -fy "${LOOP_DEV}" >"${TEST_DIR}/repair.out" 2>&1
    repair_rc=$?
    e2fsck -fn "${LOOP_DEV}" >"${TEST_DIR}/after.out" 2>&1
    after_rc=$?
    detail=$(tr '\n' '|' <"${TEST_DIR}/repair.out" | head -c 400)
    LOG_INFO "before=${before_rc} repair=${repair_rc} after=${after_rc} repair_log='${detail}'"

    if [ "${before_rc}" -ne 0 ] && [ "${after_rc}" -eq 0 ]; then
        actual="corruption=detected after_repair=clean"
    else
        actual="before=${before_rc} repair=${repair_rc} after=${after_rc}"
    fi
    assert_eq "${actual}" "corruption=detected after_repair=clean" \
        "e2fsck -fy must repair the zeroed superblock using a backup so a second check is clean"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
