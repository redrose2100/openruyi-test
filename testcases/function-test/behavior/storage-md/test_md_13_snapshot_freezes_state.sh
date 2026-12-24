#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : storage-md 13: writes to the origin after the snapshot are invisible in the snapshot
# @TC     : TC-FT-MD-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_13"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools mkfs.ext4 mount umount
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/origin-mnt" "${TEST_DIR}/snap-mnt"
    if ! snapshot_mounts; then
        LOG_ERROR "Precondition failed: cannot snapshot the mount table"
        exit 1
    fi
    w5_lvm_setup 256M
    w5_lv_create origin 32M
    mkfs.ext4 -q "/dev/${W5_VG}/origin" >"${TEST_DIR}/mkfs.log" 2>&1 || {
        LOG_ERROR "Precondition failed: mkfs.ext4 failed: $(w5_evidence "${TEST_DIR}/mkfs.log")"
        exit 1
    }
    mount "/dev/${W5_VG}/origin" "${TEST_DIR}/origin-mnt" || {
        LOG_ERROR "Precondition failed: mount origin failed"
        exit 1
    }
    printf 'before-snapshot\n' >"${TEST_DIR}/origin-mnt/a.txt"
    sync
    lvcreate -y -s "/dev/${W5_VG}/origin" -n snap -L 8M >"${TEST_DIR}/snap.log" 2>&1 || {
        LOG_ERROR "Precondition failed: lvcreate -s failed: $(w5_evidence "${TEST_DIR}/snap.log")"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'after-snapshot\n' >"${TEST_DIR}/origin-mnt/b.txt"
    sync
    mount -o ro "/dev/${W5_VG}/snap" "${TEST_DIR}/snap-mnt" >"${TEST_DIR}/snapmnt.log" 2>&1
    snap_mount_rc=$?
    origin_files=$(ls -A "${TEST_DIR}/origin-mnt" 2>/dev/null | tr '\n' ',')
    snap_files=$(ls -A "${TEST_DIR}/snap-mnt" 2>/dev/null | tr '\n' ',')
    snap_b="no"
    [ -e "${TEST_DIR}/snap-mnt/b.txt" ] && snap_b="yes"
    LOG_INFO "snap_mount_rc=${snap_mount_rc} origin='${origin_files}' snapshot='${snap_files}' snapshot_has_b=${snap_b}"

    assert_eq "snap_mount_rc=${snap_mount_rc} origin='${origin_files}' snapshot='${snap_files}'" \
        "snap_mount_rc=0 origin='a.txt,b.txt,' snapshot='a.txt,'" \
        "the snapshot must freeze the pre-snapshot state: a later origin write must not appear in it"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    for target in "${TEST_DIR}/snap-mnt" "${TEST_DIR}/origin-mnt"; do
        if mountpoint -q "${target}" 2>/dev/null; then
            umount -f "${target}" >/dev/null 2>&1 || umount -l "${target}" >/dev/null 2>&1
        fi
    done
    w5_lvm_teardown
    restore_mounts
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
