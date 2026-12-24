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
# @Desc   : storage-md 18: lvconvert --merge restores the origin to the snapshot state
# @TC     : TC-FT-MD-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_18"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools mkfs.ext4 mount umount lvconvert
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/origin-mnt"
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
    printf 'pre-merge\n' >"${TEST_DIR}/origin-mnt/data.txt"
    sync
    lvcreate -y -s "/dev/${W5_VG}/origin" -n snap -L 8M >"${TEST_DIR}/snap.log" 2>&1 || {
        LOG_ERROR "Precondition failed: lvcreate -s failed: $(w5_evidence "${TEST_DIR}/snap.log")"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'post-merge\n' >"${TEST_DIR}/origin-mnt/data.txt"
    sync
    umount "${TEST_DIR}/origin-mnt" >"${TEST_DIR}/umount.log" 2>&1
    umount_rc=$?
    lvconvert --merge "${W5_VG}/snap" >"${TEST_DIR}/merge.log" 2>&1
    merge_rc=$?
    tries=150
    snap_left="yes"
    while [ "${tries}" -gt 0 ]; do
        if [ ! -e "/dev/${W5_VG}/snap" ] && [ -b "/dev/${W5_VG}/origin" ]; then
            snap_left="no"
            break
        fi
        sleep 0.2
        tries=$((tries - 1))
    done
    mount -o ro "/dev/${W5_VG}/origin" "${TEST_DIR}/origin-mnt" >"${TEST_DIR}/remount.log" 2>&1
    remount_rc=$?
    content=$(cat "${TEST_DIR}/origin-mnt/data.txt" 2>/dev/null)
    LOG_INFO "umount_rc=${umount_rc} merge_rc=${merge_rc} snap_left=${snap_left} remount_rc=${remount_rc} content='${content}' merge_log='$(w5_evidence "${TEST_DIR}/merge.log")'"

    assert_eq "umount_rc=${umount_rc} merge_rc=${merge_rc} snapshot_consumed=${snap_left} remount_rc=${remount_rc} content='${content}'" \
        "umount_rc=0 merge_rc=0 snapshot_consumed=no remount_rc=0 content='pre-merge'" \
        "merging the snapshot must roll the origin back to the snapshot content and consume the snapshot LV"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if mountpoint -q "${TEST_DIR}/origin-mnt" 2>/dev/null; then
        umount -f "${TEST_DIR}/origin-mnt" >/dev/null 2>&1 || umount -l "${TEST_DIR}/origin-mnt" >/dev/null 2>&1
    fi
    w5_lvm_teardown
    restore_mounts
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
