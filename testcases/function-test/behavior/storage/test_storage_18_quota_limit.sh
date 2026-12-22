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
# @Desc   : storage: ext4 user quota rejects a write past the block limit (EDQUOT)
# @TC     : TC-FT-STO-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_storage_18_quota_limit"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    DNF_INSTALL "quota e2fsprogs" >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install quota/e2fsprogs"; exit 1; }
    require_cmd mkfs.ext4 mount umount losetup quotaon quotaoff quotacheck setquota runuser
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_user oeft_quota_user || { LOG_ERROR "Precondition failed: cannot create temp user"; exit 1; }
    tmp_disk 128M quota || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
    if ! loop_dev "${TMP_DISK_PATH}"; then
        fixture_skip no_loop_device "losetup -f on ${TMP_DISK_PATH} returned no block device"
    fi
    mkfs.ext4 -q -F -O quota "${LOOP_DEV}" >"${TEST_DIR}/mkfs.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "Precondition failed: mkfs.ext4 -O quota ${LOOP_DEV}: $(tail -n 5 "${TEST_DIR}/mkfs.log" | tr '\n' ' ')"
        exit 1
    fi
    mount_point "${LOOP_DEV}" ext4 || { LOG_ERROR "Precondition failed: mount ${LOOP_DEV}"; exit 1; }
    chmod 777 "${MOUNT_POINT}"
    # ext4 自带 quota 特性时仍需显式开启记账；quotacheck 失败则前置不成立。
    quotacheck -cum "${MOUNT_POINT}" >"${TEST_DIR}/quotacheck.log" 2>&1
    quotaon -u "${MOUNT_POINT}" >"${TEST_DIR}/quotaon.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "Precondition failed: quotaon -u ${MOUNT_POINT}: $(tail -n 5 "${TEST_DIR}/quotaon.log" | tr '\n' ' ')"
        exit 1
    fi
    setquota -u "${TMP_USER}" 1024 1024 0 0 "${MOUNT_POINT}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 限额 1MiB，写 4MiB 必须以 EDQUOT / ENOSPC 失败。
    runuser -u "${TMP_USER}" -- dd if=/dev/zero of="${MOUNT_POINT}/big.bin" bs=1M count=4 \
        >"${TEST_DIR}/write.out" 2>&1
    write_rc=$?
    detail=$(tr '\n' '|' <"${TEST_DIR}/write.out")
    size=$(stat -c '%s' "${MOUNT_POINT}/big.bin" 2>/dev/null)
    LOG_INFO "dd rc=${write_rc} size=${size:-<none>} output='${detail}'"

    state="accepted"
    [ "${write_rc}" -ne 0 ] && state="refused"
    assert_eq "write_beyond_quota=${state} size=${size:-<none>}" \
        "write_beyond_quota=refused size=${size:-<none>}" \
        "a 4MiB write under a 1MiB user quota must fail instead of silently truncating"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${MOUNT_POINT}" ] && mountpoint -q "${MOUNT_POINT}" 2>/dev/null; then
        quotaoff -u "${MOUNT_POINT}" >/dev/null 2>&1
    fi
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
