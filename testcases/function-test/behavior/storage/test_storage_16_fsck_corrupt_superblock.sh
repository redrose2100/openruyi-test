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
# @Desc   : storage: e2fsck detects a destroyed primary superblock
# @TC     : TC-FT-STO-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_storage_16_fsck_corrupt_superblock"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mkfs.ext4 e2fsck losetup dd truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_disk 64M corrupt || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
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

    # ext4 主超级块在偏移 1024；写零后 e2fsck 必须失败，而不是认为 fs 干净。
    dd if=/dev/zero of="${LOOP_DEV}" bs=1024 seek=1 count=2 conv=notrunc >"${TEST_DIR}/dd.log" 2>&1
    dd_rc=$?
    e2fsck -fn "${LOOP_DEV}" >"${TEST_DIR}/fsck.out" 2>&1
    fsck_rc=$?
    detail=$(tr '\n' '|' <"${TEST_DIR}/fsck.out" | head -c 500)
    LOG_INFO "dd rc=${dd_rc} e2fsck -fn rc=${fsck_rc} output='${detail}'"
    verdict="missed"
    [ "${fsck_rc}" -ne 0 ] && verdict="detected"

    assert_eq "corruption=${verdict}" \
        "corruption=detected" \
        "e2fsck -fn must report a non-zero status when the primary superblock is zeroed"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
