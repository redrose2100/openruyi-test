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
# @Desc   : storage: a loop device over a sparse image reports the image size exactly
# @TC     : TC-FT-STO-23

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_storage_23_loop_size"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd losetup blockdev truncate stat
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    tmp_disk 64M size || {
        LOG_ERROR "Precondition failed: cannot create 64M image"
        exit 1
    }
    if ! loop_dev "${TMP_DISK_PATH}"; then
        fixture_skip no_loop_device "losetup -f on ${TMP_DISK_PATH} returned no block device"
    fi
    image_bytes=$(stat -c '%s' "${TMP_DISK_PATH}")
    loop_bytes=$(blockdev --getsize64 "${LOOP_DEV}" 2>/dev/null)
    LOG_INFO "image=${image_bytes} loop=${loop_bytes} device=${LOOP_DEV}"

    # 两者不等意味着 loop 只映射了部分镜像（或镜像被截断），后续 mkfs 会建出错的 fs。
    same="no"
    [ "${image_bytes}" = "${loop_bytes}" ] && same="yes"
    assert_eq "image_bytes=${image_bytes} loop_bytes=${loop_bytes} equal=${same}" \
        "image_bytes=67108864 loop_bytes=67108864 equal=yes" \
        "loop device capacity must match the 64MiB backing image byte for byte"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
