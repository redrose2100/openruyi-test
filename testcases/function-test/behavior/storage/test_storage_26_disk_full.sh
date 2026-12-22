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
# @Desc   : storage: filling a 16MiB ext4 returns ENOSPC and keeps existing data readable
# @TC     : TC-FT-STO-26

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_storage_26_disk_full"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mkfs.ext4 mount losetup dd md5sum truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_disk 16M full || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
    if ! loop_dev "${TMP_DISK_PATH}"; then
        fixture_skip no_loop_device "losetup -f on ${TMP_DISK_PATH} returned no block device"
    fi
    mkfs.ext4 -q -F -m 0 "${LOOP_DEV}" >"${TEST_DIR}/mkfs.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "Precondition failed: mkfs.ext4 ${LOOP_DEV}: $(tail -n 5 "${TEST_DIR}/mkfs.log" | tr '\n' ' ')"
        exit 1
    fi
    mount_point "${LOOP_DEV}" ext4 || { LOG_ERROR "Precondition failed: mount ${LOOP_DEV}"; exit 1; }
    printf 'precious-data\n' >"${MOUNT_POINT}/keep.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before=$(md5sum "${MOUNT_POINT}/keep.txt" | awk '{print $1}')
    # 写满到 ENOSPC：dd 的退出码必须非零，错误必须是 No space left on device。
    dd if=/dev/zero of="${MOUNT_POINT}/fill.bin" bs=1M count=64 >"${TEST_DIR}/dd.out" 2>&1
    dd_rc=$?
    errno_state="missing"
    grep -q 'No space left on device' "${TEST_DIR}/dd.out" && errno_state="reported"
    after=$(md5sum "${MOUNT_POINT}/keep.txt" 2>/dev/null | awk '{print $1}')
    data_state="intact"
    [ "${before}" = "${after}" ] || data_state="corrupted"
    usage=$(df -h "${MOUNT_POINT}" | awk 'NR == 2 {print $5}')
    usage_state="partial"
    case "${usage}" in
    100%*) usage_state="full" ;;
    esac
    write_state="accepted"
    [ "${dd_rc}" -ne 0 ] && write_state="refused"
    LOG_INFO "dd rc=${dd_rc} errno=${errno_state} usage=${usage} data=${data_state}"

    assert_eq "write=${write_state} errno=${errno_state} data=${data_state} usage=${usage_state}" \
        "write=refused errno=reported data=intact usage=full" \
        "filling the 16MiB ext4 must fail with ENOSPC while existing data stays readable"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${MOUNT_POINT}/fill.bin" 2>/dev/null
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
