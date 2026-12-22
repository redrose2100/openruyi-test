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
# @Desc   : storage: a fresh partition table on a loop device is re-read by the kernel
# @TC     : TC-FT-STO-25

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_storage_25_loop_partition"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd sfdisk partprobe losetup blockdev truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_disk 64M part || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
    if ! loop_dev "${TMP_DISK_PATH}"; then
        fixture_skip no_loop_device "losetup -f on ${TMP_DISK_PATH} returned no block device"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'label: dos\n1: start=2048, size=65536, type=83\n' |
        sfdisk --no-reread "${LOOP_DEV}" >"${TEST_DIR}/sfdisk.log" 2>&1
    sfdisk_rc=$?
    partprobe "${LOOP_DEV}" >"${TEST_DIR}/partprobe.log" 2>&1
    partprobe_rc=$?
    # 内核异步重读分区表：轮询到上限再判定，避免把慢当成不存在。
    part="${LOOP_DEV}p1"
    part_state="missing"
    for _try in $(seq 1 20); do
        if [ -b "${part}" ]; then
            part_state="present"
            break
        fi
        sleep 0.5
    done
    lsblk -no NAME "${LOOP_DEV}" >"${TEST_DIR}/lsblk.out" 2>&1
    LOG_INFO "sfdisk=${sfdisk_rc} partprobe=${partprobe_rc} part=${part} state=${part_state} lsblk='$(tr '\n' ' ' <"${TEST_DIR}/lsblk.out")'"

    assert_eq "sfdisk=${sfdisk_rc} partprobe=${partprobe_rc} partition=${part_state}" \
        "sfdisk=0 partprobe=0 partition=present" \
        "after sfdisk + partprobe the kernel must expose ${part} as a block device"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
