#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   LVM PV/VG/LV create, extend, shrink and cleanup
# @TC        :   TC-TR-0009-03
# @Upstream  :   testcases/functional/storage-fs/TC-TR-0009-03.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_storage_fs_lvm"
MNT="/mnt/lv_test"
IMG="${TEST_DIR}/lvm.img"
VG="ruyivg"
LV_NAME="ruyilv"
LV="/dev/${VG}/${LV_NAME}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "lvm2 e2fsprogs util-linux"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${MNT}"
    dd if=/dev/zero of="${IMG}" bs=1M count=2048 status=none
    DEV=$(losetup --find --show "${IMG}")
    ROOT_DEV=$(findmnt -n -o SOURCE /)
    if [ -z "${DEV}" ] || [ "${DEV}" = "${ROOT_DEV}" ]; then
        LOG_ERROR "invalid loop device: DEV='${DEV}' root='${ROOT_DEV}'"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: the image exists, is a loop device and is not the root device.
    test -s "${IMG}" && printf '%s\n' "${DEV}" | grep -qE '^/dev/loop[0-9]+$' && test "${DEV}" != "${ROOT_DEV}"
    CHECK_RESULT $? 0 0 "test device invalid: DEV='${DEV}' root='${ROOT_DEV}'"

    # Expected result 2: pvcreate, vgcreate and lvcreate all succeed.
    pvcreate -f "${DEV}" >"${TEST_DIR}/pvcreate.log" 2>&1
    pv_rc=$?
    vgcreate "${VG}" "${DEV}" >"${TEST_DIR}/vgcreate.log" 2>&1
    vg_rc=$?
    lvcreate -n "${LV_NAME}" -L 512M "${VG}" >"${TEST_DIR}/lvcreate.log" 2>&1
    lv_rc=$?
    test "${pv_rc}" -eq 0 && test "${vg_rc}" -eq 0 && test "${lv_rc}" -eq 0
    CHECK_RESULT $? 0 0 "LVM creation failed: pv=${pv_rc} vg=${vg_rc} lv=${lv_rc}"

    # Expected result 3: filesystem, mount, data and about 488M capacity.
    mkfs.ext4 -q -F "${LV}" >"${TEST_DIR}/mkfs.log" 2>&1
    mount -t ext4 "${LV}" "${MNT}"
    mount_rc=$?
    echo "lvm-data" >"${MNT}/file.txt"
    df_total=$(df -h "${MNT}" | awk 'NR==2 {print $2}')
    content=$(cat "${MNT}/file.txt")
    test "${mount_rc}" -eq 0 && test "${content}" = "lvm-data" && printf '%s\n' "${df_total}" | grep -q "488M"
    CHECK_RESULT $? 0 0 "initial LV filesystem mismatch: mount=${mount_rc} df='${df_total}' content='${content}'"

    # Expected result 4a: lvextend+resize2fs report 1.00g.
    lvextend -L +512M "${LV}" >"${TEST_DIR}/lvextend.log" 2>&1
    extend_rc=$?
    resize2fs "${LV}" >"${TEST_DIR}/growfs.log" 2>&1
    growfs_rc=$?
    lv_size=$(lvs --noheadings -o lv_size "${LV}" | tr -d ' ')
    test "${extend_rc}" -eq 0 && test "${growfs_rc}" -eq 0 && test "${lv_size}" = "1.00g"
    CHECK_RESULT $? 0 0 "LV extend mismatch: extend=${extend_rc} resize=${growfs_rc} size='${lv_size}'"

    # Expected result 4b: the filesystem grows to about 991M.
    df_total=$(df -h "${MNT}" | awk 'NR==2 {print $2}')
    printf '%s\n' "${df_total}" | grep -q "991M"
    CHECK_RESULT $? 0 0 "filesystem did not grow to about 991M: '${df_total}'"

    # Expected result 4c: existing data is still intact.
    content=$(cat "${MNT}/file.txt")
    test "${content}" = "lvm-data"
    CHECK_RESULT $? 0 0 "data lost after extend: '${content}'"

    # Expected result 5a: shrink reports 512.00m.
    umount "${MNT}"
    e2fsck -fy "${LV}" >"${TEST_DIR}/fsck.log" 2>&1
    resize2fs "${LV}" 488M >"${TEST_DIR}/shrinkfs.log" 2>&1
    shrinkfs_rc=$?
    lvreduce -L 512M -f "${LV}" >"${TEST_DIR}/lvreduce.log" 2>&1
    reduce_rc=$?
    lv_size=$(lvs --noheadings -o lv_size "${LV}" | tr -d ' ')
    test "${shrinkfs_rc}" -eq 0 && test "${reduce_rc}" -eq 0 && test "${lv_size}" = "512.00m"
    CHECK_RESULT $? 0 0 "LV shrink mismatch: resize=${shrinkfs_rc} reduce=${reduce_rc} size='${lv_size}'"

    # Expected result 5b: the filesystem shrinks back to about 488M.
    mount -t ext4 "${LV}" "${MNT}"
    remount_rc=$?
    df_total=$(df -h "${MNT}" 2>/dev/null | awk 'NR==2 {print $2}')
    printf '%s\n' "${df_total}" | grep -q "488M"
    CHECK_RESULT $? 0 0 "filesystem did not shrink to about 488M: '${df_total}'"

    # Expected result 5c: data is still readable after remount.
    content=$(cat "${MNT}/file.txt")
    test "${remount_rc}" -eq 0 && test "${content}" = "lvm-data"
    CHECK_RESULT $? 0 0 "data lost after shrink: mount=${remount_rc} content='${content}'"

    # Expected result 6a: the mount point is unmounted.
    umount "${MNT}"
    mounted_now=$(findmnt -n "${MNT}" 2>/dev/null)
    test -z "${mounted_now}"
    CHECK_RESULT $? 0 0 "mount point ${MNT} is still mounted: ${mounted_now}"

    # Expected result 6b: LV, VG and PV are all removed.
    lvremove -f "${LV}" >"${TEST_DIR}/lvremove.log" 2>&1
    vgremove -f "${VG}" >"${TEST_DIR}/vgremove.log" 2>&1
    pvremove -f "${DEV}" >"${TEST_DIR}/pvremove.log" 2>&1
    leftover="$(pvs --noheadings 2>/dev/null)$(vgs --noheadings 2>/dev/null)$(lvs --noheadings 2>/dev/null)$(dmsetup ls 2>/dev/null | grep "${VG}")"
    test -z "${leftover}"
    CHECK_RESULT $? 0 0 "LVM objects remain: '${leftover}'"

    # Expected result 6c: the loop device is released.
    losetup -d "${DEV}"
    losetup -a >"${TEST_DIR}/losetup.log" 2>&1
    ! grep -q "${DEV}" "${TEST_DIR}/losetup.log"
    CHECK_RESULT $? 0 0 "loop device ${DEV} is still attached"

    # Expected result 6d: image and mount point are removed.
    rm -rf "${TEST_DIR}" "${MNT}"
    test ! -e "${IMG}" && test ! -e "${MNT}"
    CHECK_RESULT $? 0 0 "cleanup left artifacts: image=$(test -e "${IMG}" && echo yes || echo no) mnt=$(test -e "${MNT}" && echo yes || echo no)"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if mountpoint -q "${MNT}" 2>/dev/null; then
        umount -l "${MNT}" >/dev/null 2>&1
    fi
    if [ -e "${LV}" ]; then
        lvremove -f "${LV}" >/dev/null 2>&1
    fi
    if vgs "${VG}" >/dev/null 2>&1; then
        vgremove -f "${VG}" >/dev/null 2>&1
    fi
    if [ -n "${DEV:-}" ]; then
        pvremove -f "${DEV}" >/dev/null 2>&1
        losetup -d "${DEV}" >/dev/null 2>&1
    fi
    rm -rf "${TEST_DIR}" "${MNT}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
