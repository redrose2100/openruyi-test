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
# @Desc   : storage: mount --move transfers a mounted fs to a new target and keeps data readable
# @TC     : TC-FT-STO-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_storage_10_mount_move"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mkfs.ext4 mount umount losetup truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/a" "${TEST_DIR}/b"
    tmp_disk 64M move || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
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

    mount "${LOOP_DEV}" "${TEST_DIR}/a" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    printf 'move-payload\n' >"${TEST_DIR}/a/file.txt"
    mount --move "${TEST_DIR}/a" "${TEST_DIR}/b" >"${TEST_DIR}/move.log" 2>&1
    move_rc=$?
    a_state="mounted"
    mountpoint -q "${TEST_DIR}/a" || a_state="empty"
    b_state="empty"
    mountpoint -q "${TEST_DIR}/b" && b_state="mounted"
    content=$(head -n 1 "${TEST_DIR}/b/file.txt" 2>/dev/null)
    content_state="missing"
    [ "${content}" = "move-payload" ] && content_state="readable"

    assert_eq "mount=${mount_rc} move=${move_rc} source=${a_state} target=${b_state} data=${content_state}" \
        "mount=0 move=0 source=empty target=mounted data=readable" \
        "mount --move must detach the source mount and keep the payload readable at the target"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    umount "${TEST_DIR}/b" >/dev/null 2>&1
    umount "${TEST_DIR}/a" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
