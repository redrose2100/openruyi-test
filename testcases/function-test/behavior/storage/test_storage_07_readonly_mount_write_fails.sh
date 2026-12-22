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
# @Desc   : storage A06: remounting a mounted fs read-only makes writes fail, data stays intact
# @TC     : TC-FT-STO-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_storage_07_readonly_mount"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mkfs.ext4 mount umount losetup truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_disk 64M rwfs || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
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
    printf 'original-content\n' >"${MOUNT_POINT}/keep.txt"
    before=$(md5sum "${MOUNT_POINT}/keep.txt" | awk '{print $1}')

    mount -o remount,ro "${MOUNT_POINT}" >"${TEST_DIR}/remount.log" 2>&1
    ro_rc=$?
    printf 'must-not-land\n' >"${MOUNT_POINT}/blocked.txt" 2>"${TEST_DIR}/write.err"
    write_rc=$?
    errno_state="missing"
    grep -q 'Read-only file system' "${TEST_DIR}/write.err" && errno_state="reported"

    mount -o remount,rw "${MOUNT_POINT}" >/dev/null 2>&1
    after=$(md5sum "${MOUNT_POINT}/keep.txt" 2>/dev/null | awk '{print $1}')
    blocked_state="absent"
    [ -e "${MOUNT_POINT}/blocked.txt" ] && blocked_state="present"

    write_state="accepted"
    [ "${write_rc}" -ne 0 ] && write_state="refused"
    # 只读挂载必须"报错 + 不落盘 + 不破坏已有数据"三者同时成立。
    assert_eq "remount_ro=${ro_rc} write=${write_state} errno=${errno_state} blocked=${blocked_state} data=$([ "${before}" = "${after}" ] && echo intact || echo changed)" \
        "remount_ro=0 write=refused errno=reported blocked=absent data=intact" \
        "writes on a read-only ext4 must fail with EROFS and leave existing data unchanged"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${MOUNT_POINT}" ] && mountpoint -q "${MOUNT_POINT}" 2>/dev/null; then
        mount -o remount,rw "${MOUNT_POINT}" >/dev/null 2>&1
    fi
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
