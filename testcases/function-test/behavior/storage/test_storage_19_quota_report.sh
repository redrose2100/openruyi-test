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
# @Desc   : storage: repquota reports the blocks a user actually consumed
# @TC     : TC-FT-STO-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_storage_19_quota_report"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    DNF_INSTALL "quota e2fsprogs" >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install quota/e2fsprogs"; exit 1; }
    require_cmd mkfs.ext4 mount losetup quotaon quotaoff quotacheck setquota repquota runuser
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_user oeft_quota_report || { LOG_ERROR "Precondition failed: cannot create temp user"; exit 1; }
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
    quotacheck -cum "${MOUNT_POINT}" >"${TEST_DIR}/quotacheck.log" 2>&1
    quotaon -u "${MOUNT_POINT}" >"${TEST_DIR}/quotaon.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "Precondition failed: quotaon -u ${MOUNT_POINT}: $(tail -n 5 "${TEST_DIR}/quotaon.log" | tr '\n' ' ')"
        exit 1
    fi
    setquota -u "${TMP_USER}" 8192 8192 0 0 "${MOUNT_POINT}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    runuser -u "${TMP_USER}" -- dd if=/dev/zero of="${MOUNT_POINT}/usage.bin" bs=512 count=64 \
        >"${TEST_DIR}/write.out" 2>&1
    write_rc=$?
    sync
    repquota -u "${MOUNT_POINT}" >"${TEST_DIR}/report.out" 2>&1
    report_rc=$?
    # repquota 的块数是 KiB 整数；取该用户行的第 4 列（blocks）。
    blocks=$(awk -v u="${TMP_USER}" '$1 == u {print $3}' "${TEST_DIR}/report.out" | head -n 1)
    LOG_INFO "dd rc=${write_rc} repquota rc=${report_rc} blocks='${blocks}'"

    usage="zero"
    case "${blocks}" in
    '' | 0) usage="zero" ;;
    *[!0-9]*) usage="unknown" ;;
    *) usage="nonzero" ;;
    esac
    assert_eq "write=${write_rc} report=${report_rc} usage=${usage}" \
        "write=0 report=0 usage=nonzero" \
        "repquota must account the 32KiB written by ${TMP_USER} (usage column non-zero)"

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
