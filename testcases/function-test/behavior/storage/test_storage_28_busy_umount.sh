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
# @Desc   : storage: umount refuses a busy mount and succeeds once the user is gone
# @TC     : TC-FT-STO-28

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_storage_28_busy_umount"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mkfs.ext4 mount umount losetup truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_disk 64M busy || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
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
    printf 'held-open\n' >"${MOUNT_POINT}/held.txt"
    # 本 shell 持有 fd 时 umount 必须 EBUSY；释放后必须成功。
    exec 9<"${MOUNT_POINT}/held.txt"
    umount "${MOUNT_POINT}" >"${TEST_DIR}/busy.log" 2>&1
    busy_rc=$?
    busy_state="mounted"
    mountpoint -q "${MOUNT_POINT}" || busy_state="detached"
    exec 9<&-
    umount "${MOUNT_POINT}" >"${TEST_DIR}/after.log" 2>&1
    after_rc=$?
    after_state="mounted"
    mountpoint -q "${MOUNT_POINT}" && after_state="mounted" || after_state="detached"

    assert_eq "busy_umount=${busy_rc} busy_state=${busy_state} after_release=${after_rc} final=${after_state}" \
        "busy_umount=1 busy_state=mounted after_release=0 final=detached" \
        "umount must fail with EBUSY while a file is open and succeed after it is closed"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    exec 9<&- 2>/dev/null
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
