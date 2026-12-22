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
# @Desc   : storage: LVM PV/VG/LV lifecycle works and tears down without residue
# @TC     : TC-FT-STO-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_storage_20_lvm_lifecycle"
VG="oeft_vg"
LV="oeft_lv"

function lvm_cleanup() {
    if [ -d "/dev/${VG}" ]; then
        umount "/dev/${VG}/${LV}" >/dev/null 2>&1
        lvremove -f "/dev/${VG}/${LV}" >/dev/null 2>&1
        vgremove -f "${VG}" >/dev/null 2>&1
    fi
    [ -n "${LOOP1}" ] && pvremove -ff -y "${LOOP1}" >/dev/null 2>&1
    [ -n "${LOOP2}" ] && pvremove -ff -y "${LOOP2}" >/dev/null 2>&1
    return 0
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    DNF_INSTALL lvm2 >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install lvm2"; exit 1; }
    require_cmd pvcreate vgcreate lvcreate pvs vgs lvs mkfs.ext4 mount losetup truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_disk 64M lvm1 || { LOG_ERROR "Precondition failed: cannot create first image"; exit 1; }
    IMG1=${TMP_DISK_PATH}
    tmp_disk 64M lvm2 || { LOG_ERROR "Precondition failed: cannot create second image"; exit 1; }
    IMG2=${TMP_DISK_PATH}
    if ! loop_dev "${IMG1}"; then
        fixture_skip no_loop_device "losetup -f on ${IMG1} returned no block device"
    fi
    LOOP1=${LOOP_DEV}
    if ! loop_dev "${IMG2}"; then
        fixture_skip no_loop_device "losetup -f on ${IMG2} returned no block device"
    fi
    LOOP2=${LOOP_DEV}
    LOOP_DEV=${LOOP1}
    lvm_cleanup
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    pvcreate -ff -y "${LOOP1}" "${LOOP2}" >"${TEST_DIR}/pv.log" 2>&1
    pv_rc=$?
    vgcreate "${VG}" "${LOOP1}" "${LOOP2}" >"${TEST_DIR}/vg.log" 2>&1
    vg_rc=$?
    lvcreate -y -L 32M -n "${LV}" "${VG}" >"${TEST_DIR}/lv.log" 2>&1
    lv_rc=$?
    lv_path="/dev/${VG}/${LV}"
    mkfs.ext4 -q -F "${lv_path}" >"${TEST_DIR}/mkfs.log" 2>&1
    mkfs_rc=$?
    mkdir -p "${TEST_DIR}/mnt"
    mount "${lv_path}" "${TEST_DIR}/mnt" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    printf 'lvm-payload\n' >"${TEST_DIR}/mnt/file.txt"
    content=$(head -n 1 "${TEST_DIR}/mnt/file.txt" 2>/dev/null)
    umount "${TEST_DIR}/mnt" >/dev/null 2>&1

    # 逐层拆回去；残留的 PV/VG 会污染后续用例的 pvs 输出。
    lvremove -f "${lv_path}" >"${TEST_DIR}/lvrm.log" 2>&1
    lvrm_rc=$?
    vgremove -f "${VG}" >"${TEST_DIR}/vgrm.log" 2>&1
    vgrm_rc=$?
    pvremove -ff -y "${LOOP1}" "${LOOP2}" >"${TEST_DIR}/pvrm.log" 2>&1
    pvrm_rc=$?
    residue=$(pvs --noheadings -o pv_name 2>/dev/null | grep -c -e "${LOOP1}" -e "${LOOP2}")

    if [ "${pv_rc}" -eq 0 ] && [ "${vg_rc}" -eq 0 ] && [ "${lv_rc}" -eq 0 ] && [ "${mount_rc}" -eq 0 ] &&
        [ "${content}" = "lvm-payload" ] && [ "${lvrm_rc}" -eq 0 ] && [ "${vgrm_rc}" -eq 0 ] &&
        [ "${pvrm_rc}" -eq 0 ] && [ "${residue}" -eq 0 ]; then
        actual="lifecycle=ok residue=none"
    else
        actual="pv=${pv_rc} vg=${vg_rc} lv=${lv_rc} mkfs=${mkfs_rc} mount=${mount_rc} payload=${content:-<missing>} lvrm=${lvrm_rc} vgrm=${vgrm_rc} pvrm=${pvrm_rc} residue=${residue}"
    fi
    assert_eq "${actual}" "lifecycle=ok residue=none" \
        "PV/VG/LV create, mount, write and teardown must all succeed with no PV residue"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    lvm_cleanup
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
