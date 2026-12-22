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
# @Desc   : storage: an LVM snapshot keeps the point-in-time content after the origin changes
# @TC     : TC-FT-STO-22

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_storage_22_lvm_snapshot"
VG="oeft_vg_snap"
LV="oeft_lv_snap"
SNAP="oeft_snap"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    DNF_INSTALL lvm2 >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install lvm2"; exit 1; }
    require_cmd pvcreate vgcreate lvcreate mkfs.ext4 mount umount losetup truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/origin" "${TEST_DIR}/snap"
    tmp_disk 128M snap || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
    if ! loop_dev "${TMP_DISK_PATH}"; then
        fixture_skip no_loop_device "losetup -f on ${TMP_DISK_PATH} returned no block device"
    fi
    pvcreate -ff -y "${LOOP_DEV}" >/dev/null 2>&1
    vgcreate "${VG}" "${LOOP_DEV}" >/dev/null 2>&1
    lvcreate -y -L 64M -n "${LV}" "${VG}" >/dev/null 2>&1
    mkfs.ext4 -q -F "/dev/${VG}/${LV}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mount "/dev/${VG}/${LV}" "${TEST_DIR}/origin" || {
        LOG_ERROR "Precondition failed: cannot mount origin LV"
        assert_eq "origin_mount=failed" "origin_mount=ok" "origin LV must mount before snapshotting"
        LOG_INFO "End to run test."
        return 0
    }
    printf 'version-one\n' >"${TEST_DIR}/origin/state.txt"
    sync
    umount "${TEST_DIR}/origin"
    lvcreate -y -s -L 32M -n "${SNAP}" "/dev/${VG}/${LV}" >"${TEST_DIR}/snap.log" 2>&1
    snap_rc=$?

    # 快照建立后再改 origin，快照里必须仍是 version-one。
    mount "/dev/${VG}/${LV}" "${TEST_DIR}/origin" >/dev/null 2>&1
    printf 'version-two\n' >"${TEST_DIR}/origin/state.txt"
    sync
    mount -o ro "/dev/${VG}/${SNAP}" "${TEST_DIR}/snap" >"${TEST_DIR}/snapmount.log" 2>&1
    mount_rc=$?
    snap_content=$(head -n 1 "${TEST_DIR}/snap/state.txt" 2>/dev/null)
    origin_content=$(head -n 1 "${TEST_DIR}/origin/state.txt" 2>/dev/null)

    assert_eq "snapshot=${snap_rc} mount=${mount_rc} snap_content=${snap_content:-<missing>} origin_content=${origin_content:-<missing>}" \
        "snapshot=0 mount=0 snap_content=version-one origin_content=version-two" \
        "the LVM snapshot must expose the pre-modification content while the origin moved on"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    umount "${TEST_DIR}/snap" >/dev/null 2>&1
    umount "${TEST_DIR}/origin" >/dev/null 2>&1
    lvremove -f "/dev/${VG}/${SNAP}" >/dev/null 2>&1
    lvremove -f "/dev/${VG}/${LV}" >/dev/null 2>&1
    vgremove -f "${VG}" >/dev/null 2>&1
    [ -n "${LOOP_DEV}" ] && pvremove -ff -y "${LOOP_DEV}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
