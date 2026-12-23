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
# Target the shrink step resizes the filesystem to, in MB. The assertion below and
# resize2fs read the same variable so they cannot drift apart.
FS_TARGET_SHRINK=488

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "lvm2 e2fsprogs util-linux"
    rpm -q lvm2 e2fsprogs >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "lvs/e2fsck are required by the shrink checks but the packages are not installed"
    LOG_INFO "tools: $(command -v lvs) $(command -v e2fsck)"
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

    # Expected result 3: filesystem, mount, data and a capacity that matches the
    # LV. df follows the filesystem, so the baseline is the LV size.
    mkfs.ext4 -q -F "${LV}" >"${TEST_DIR}/mkfs.log" 2>&1
    mount -t ext4 "${LV}" "${MNT}"
    mount_rc=$?
    echo "lvm-data" >"${MNT}/file.txt"
    lv_m=$(lvs --noheadings -o lv_size --units m --nosuffix "${LV}" | tr -d ' ')
    lv_i=${lv_m%.*}
    tol=$(( lv_i * 5 / 100 ))
    [ "${tol}" -lt 40 ] && tol=40
    fs_m=$(df -m --output=size "${MNT}" | tail -n 1 | tr -d ' ')
    content=$(cat "${MNT}/file.txt")
    test "${mount_rc}" -eq 0 && test "${content}" = "lvm-data" &&
        test "${fs_m}" -ge $(( lv_i - tol )) && test "${fs_m}" -le $(( lv_i + 2 ))
    CHECK_RESULT $? 0 0 "initial LV filesystem mismatch: mount=${mount_rc} fs=${fs_m}M outside lv=${lv_i}M -${tol} .. +2, content='${content}'"

    # Expected result 4a: lvextend+resize2fs report 1024M. Judged in MB without a
    # unit suffix: `lvs` default units and rounding are not a contract, so the old
    # `test "${lv_size}" = "1.00g"` was both a unit pin and a formatter pin.
    lvextend -L 1024M "${LV}" >"${TEST_DIR}/lvextend.log" 2>&1
    extend_rc=$?
    resize2fs "${LV}" >"${TEST_DIR}/growfs.log" 2>&1
    growfs_rc=$?
    lv_size=$(lvs --noheadings -o lv_size --units m --nosuffix "${LV}" | tr -d ' ')
    test "${extend_rc}" -eq 0 && test "${growfs_rc}" -eq 0 &&
        awk -v s="${lv_size}" 'BEGIN{exit !(s >= 1022 && s <= 1026)}'
    CHECK_RESULT $? 0 0 "LV extend mismatch: extend=${extend_rc} resize=${growfs_rc} size='${lv_size}'M, expected 1024M"

    # Expected result 4b: resize2fs fills the extended LV, so the baseline is the
    # LV size and df is judged as a range below it.
    lv_m=$(lvs --noheadings -o lv_size --units m --nosuffix "${LV}" | tr -d ' ')
    lv_i=${lv_m%.*}
    tol=$(( lv_i * 5 / 100 ))
    [ "${tol}" -lt 40 ] && tol=40
    fs_m=$(df -m --output=size "${MNT}" | tail -n 1 | tr -d ' ')
    test "${fs_m}" -ge $(( lv_i - tol )) && test "${fs_m}" -le $(( lv_i + 2 ))
    CHECK_RESULT $? 0 0 "grown filesystem ${fs_m}M is outside LV ${lv_i}M -${tol} .. +2"

    # Expected result 4c: existing data is still intact.
    content=$(cat "${MNT}/file.txt")
    test "${content}" = "lvm-data"
    CHECK_RESULT $? 0 0 "data lost after extend: '${content}'"

    # Expected result 5a: the LV is 512M and the shrunk filesystem passes a
    # read-only consistency check. lvs reports the logical size, which is what
    # lvreduce -L 512M pins, so it is judged against 512M +-2M.
    umount "${MNT}"
    # The pre-shrink check must have passed: 0 = clean, 1 = errors corrected. The rc
    # used to be thrown away, which is how a fs that e2fsck could not fix reached the
    # shrink with only resize2fs' own rc left to speak for it.
    e2fsck -fy "${LV}" >"${TEST_DIR}/fsck.log" 2>&1
    fsck_rc=$?
    test "${fsck_rc}" -le 1
    CHECK_RESULT $? 0 0 "e2fsck -fy before the shrink failed, rc=${fsck_rc}: $(tail -n 10 "${TEST_DIR}/fsck.log")"
    resize2fs "${LV}" "${FS_TARGET_SHRINK}M" >"${TEST_DIR}/shrinkfs.log" 2>&1
    shrinkfs_rc=$?
    lvreduce -L 512M -f "${LV}" >"${TEST_DIR}/lvreduce.log" 2>&1
    reduce_rc=$?
    lv_size_m=$(lvs --noheadings -o lv_size --units m --nosuffix "${LV}" | tr -d ' ')
    test "${shrinkfs_rc}" -eq 0 && test "${reduce_rc}" -eq 0 &&
        awk -v s="${lv_size_m}" 'BEGIN{exit !(s>=510 && s<=514)}'
    CHECK_RESULT $? 0 0 "LV shrink mismatch: resize=${shrinkfs_rc} reduce=${reduce_rc} size=${lv_size_m}M, expected about 512M: $(lvs --noheadings -o lv_size --units m --nosuffix "${LV}")"

    # A read-only check needs the device unmounted; assert that instead of
    # assuming the umount above still holds.
    umount "${MNT}" >/dev/null 2>&1
    ! mountpoint -q "${MNT}"
    CHECK_RESULT $? 0 0 "${MNT} is still mounted, e2fsck -f -n cannot run on a mounted filesystem"

    e2fsck -f -n "${LV}" >"${TEST_DIR}/fsck-readonly.log" 2>&1
    e2fsck_rc=$?
    test "${e2fsck_rc}" -le 1
    CHECK_RESULT $? 0 0 "e2fsck -n reported unfixed errors, rc=${e2fsck_rc}: $(tail -n 20 "${TEST_DIR}/fsck-readonly.log")"

    # Expected result 5b: the shrunk filesystem matches the resize target. The
    # resize2fs target lives in FS_TARGET_SHRINK and df reports the filesystem,
    # which is smaller than the LV by the ext4 metadata reserve.
    mount -t ext4 "${LV}" "${MNT}"
    remount_rc=$?
    tol=$(( FS_TARGET_SHRINK * 5 / 100 ))
    [ "${tol}" -lt 40 ] && tol=40
    fs_m=$(df -m --output=size "${MNT}" | tail -n 1 | tr -d ' ')
    test "${remount_rc}" -eq 0 && test "${fs_m}" -ge $(( FS_TARGET_SHRINK - tol )) && test "${fs_m}" -le $(( FS_TARGET_SHRINK + 2 ))
    CHECK_RESULT $? 0 0 "shrunk filesystem size ${fs_m}M is outside ${FS_TARGET_SHRINK}-${tol} .. +2, mount=${remount_rc}"

    # Expected result 5c: data is still readable after remount.
    content=$(cat "${MNT}/file.txt")
    test "${remount_rc}" -eq 0 && test "${content}" = "lvm-data"
    CHECK_RESULT $? 0 0 "data lost after shrink: mount=${remount_rc} content='${content}'"

    # Expected result 6a: the mount point is unmounted.
    umount "${MNT}"
    mounted_now=$(findmnt -n "${MNT}" 2>/dev/null)
    test -z "${mounted_now}"
    CHECK_RESULT $? 0 0 "mount point ${MNT} is still mounted: ${mounted_now}"

    # Expected result 6b: LV, VG and PV are all removed. The positive control comes
    # first: the same queries have to see the objects now, otherwise the empty output
    # below only proves that pvs/vgs/lvs/dmsetup print nothing (a missing binary and
    # a clean host look identical), which is exactly what the old one-liner did.
    lv_seen_before=$(lvs --noheadings -o lv_name "${VG}" 2>/dev/null | tr -d ' ')
    dm_seen_before=$(dmsetup ls 2>/dev/null | grep -c "${VG}")
    test "${lv_seen_before}" = "${LV_NAME}" && test "${dm_seen_before}" -gt 0
    CHECK_RESULT $? 0 0 "lvs/dmsetup do not see ${VG}/${LV_NAME} before the removal (lv='${lv_seen_before}' dm=${dm_seen_before}), so the removal check below would be vacuous"
    lvremove -f "${LV}" >"${TEST_DIR}/lvremove.log" 2>&1
    lv_rm_rc=$?
    vgremove -f "${VG}" >"${TEST_DIR}/vgremove.log" 2>&1
    vg_rm_rc=$?
    pvremove -f "${DEV}" >"${TEST_DIR}/pvremove.log" 2>&1
    pv_rm_rc=$?
    pvs_out=$(pvs --noheadings 2>/dev/null)
    pvs_rc=$?
    vgs_out=$(vgs --noheadings 2>/dev/null)
    vgs_rc=$?
    lvs_out=$(lvs --noheadings 2>/dev/null)
    lvs_rc=$?
    dmout=$(dmsetup ls 2>/dev/null)
    dm_rc=$?
    # dmsetup returns 1 on an empty table, which is "nothing left" and not an error;
    # the positive control above already proved the binary works.
    test "${lv_rm_rc}" -eq 0 && test "${vg_rm_rc}" -eq 0 && test "${pv_rm_rc}" -eq 0 &&
        test "${pvs_rc}" -eq 0 && test "${vgs_rc}" -eq 0 && test "${lvs_rc}" -eq 0 &&
        test "${dm_rc}" -le 1 && test -z "${pvs_out}${vgs_out}${lvs_out}" &&
        ! printf '%s\n' "${dmout}" | grep -q "${VG}"
    CHECK_RESULT $? 0 0 "LVM objects remain or an LVM tool failed: rm=${lv_rm_rc}/${vg_rm_rc}/${pv_rm_rc} query_rc=${pvs_rc}/${vgs_rc}/${lvs_rc}/${dm_rc} pvs='${pvs_out}' vgs='${vgs_out}' lvs='${lvs_out}' dm='${dmout}'"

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
