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
# @Desc   : storage: loop-backed ext4 survives an unmount/remount roundtrip with data intact
# @TC     : TC-FT-STO-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_storage_06_mount_roundtrip"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mkfs.ext4 mount umount losetup md5sum truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_disk 64M roundtrip || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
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

    mount_point "${LOOP_DEV}" ext4 || {
        LOG_ERROR "Precondition failed: mount ${LOOP_DEV} failed"
        assert_eq "mount=failed" "mount=ok" "mount of the loop filesystem must succeed"
        LOG_INFO "End to run test."
        return 0
    }
    printf 'openruyi storage roundtrip\n' >"${MOUNT_POINT}/payload.txt"
    before=$(md5sum "${MOUNT_POINT}/payload.txt" 2>/dev/null | awk '{print $1}')
    umount "${MOUNT_POINT}" >"${TEST_DIR}/umount.log" 2>&1
    umount_rc=$?
    mount "${LOOP_DEV}" "${MOUNT_POINT}" >"${TEST_DIR}/mount2.log" 2>&1
    mount_rc=$?
    after=$(md5sum "${MOUNT_POINT}/payload.txt" 2>/dev/null | awk '{print $1}')
    LOG_INFO "md5 before='${before:-<none>}' after='${after:-<none>}' umount=${umount_rc} remount=${mount_rc}"

    if [ "${umount_rc}" -eq 0 ] && [ "${mount_rc}" -eq 0 ] && [ -n "${before}" ] && [ "${before}" = "${after}" ]; then
        state="intact"
    else
        state="broken"
    fi
    assert_eq "umount=${umount_rc} remount=${mount_rc} data=${state}" \
        "umount=0 remount=0 data=intact" \
        "ext4 payload must survive an unmount/remount cycle byte-for-byte"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
