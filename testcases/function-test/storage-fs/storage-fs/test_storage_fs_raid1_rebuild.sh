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
# @Desc      :   software RAID1 degrade, rebuild and reassemble
# @TC        :   TC-TR-0009-05
# @Upstream  :   testcases/functional/storage-fs/TC-TR-0009-05.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_storage_fs_raid1"
MNT="/mnt/md0"
MD="/dev/md0"

function wait_mdstat() {
    local pattern=$1
    local i
    for i in $(seq 1 120); do
        grep -qE "${pattern}" /proc/mdstat && return 0
        sleep 2
    done
    return 1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "mdadm e2fsprogs util-linux"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${MNT}"
    dd if=/dev/zero of="${TEST_DIR}/l1.img" bs=1M count=600 status=none
    dd if=/dev/zero of="${TEST_DIR}/l2.img" bs=1M count=600 status=none
    L1=$(losetup --find --show "${TEST_DIR}/l1.img")
    L2=$(losetup --find --show "${TEST_DIR}/l2.img")
    if [ -z "${L1}" ] || [ -z "${L2}" ]; then
        LOG_ERROR "failed to create loop devices"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: both loop member devices exist.
    test -b "${L1}" && test -b "${L2}" && test "${L1}" != "${L2}"
    CHECK_RESULT $? 0 0 "loop members invalid: L1='${L1}' L2='${L2}'"

    # Expected result 2: RAID1 is created and reaches [2/2] [UU].
    mdadm --create "${MD}" --level=raid1 --raid-devices=2 --run "${L1}" "${L2}" >"${TEST_DIR}/create.log" 2>&1
    create_rc=$?
    wait_mdstat '\[2/2\] \[UU\]'
    wait_rc=$?
    test "${create_rc}" -eq 0 && test "${wait_rc}" -eq 0
    CHECK_RESULT $? 0 0 "RAID1 initialisation failed: create=${create_rc} wait=${wait_rc}: $(cat /proc/mdstat)"

    # Expected result 3: ext4, mount, write and md5 all succeed.
    mkfs.ext4 -q -F "${MD}" >"${TEST_DIR}/mkfs.log" 2>&1
    mount -t ext4 "${MD}" "${MNT}"
    mount_rc=$?
    echo "raid-data" >"${MNT}/file.txt"
    md5_before=$(md5sum "${MNT}/file.txt" | awk '{print $1}')
    content=$(cat "${MNT}/file.txt")
    test "${mount_rc}" -eq 0 && test "${content}" = "raid-data" && test -n "${md5_before}"
    CHECK_RESULT $? 0 0 "RAID1 filesystem/write failed: mount=${mount_rc} content='${content}'"

    # Expected result 4: after failing one member the array is [U_] and data is readable.
    mdadm "${MD}" --fail "${L2}" >"${TEST_DIR}/fail.log" 2>&1
    fail_rc=$?
    mdadm "${MD}" --remove "${L2}" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    sleep 2
    degraded_stat=$(cat /proc/mdstat)
    content=$(cat "${MNT}/file.txt")
    test "${fail_rc}" -eq 0 && test "${remove_rc}" -eq 0 &&
        printf '%s\n' "${degraded_stat}" | grep -q "\[U_\]" && test "${content}" = "raid-data"
    CHECK_RESULT $? 0 0 "degraded state mismatch: fail=${fail_rc} remove=${remove_rc} content='${content}': ${degraded_stat}"

    # Expected result 5a: rebuild restores [2/2] [UU].
    mdadm --zero-superblock "${L2}" >"${TEST_DIR}/zero.log" 2>&1
    zero_rc=$?
    mdadm "${MD}" --add "${L2}" >"${TEST_DIR}/add.log" 2>&1
    add_rc=$?
    wait_mdstat '\[2/2\] \[UU\]'
    rebuild_rc=$?
    test "${zero_rc}" -eq 0 && test "${add_rc}" -eq 0 && test "${rebuild_rc}" -eq 0
    CHECK_RESULT $? 0 0 "rebuild did not reach [UU]: zero=${zero_rc} add=${add_rc} wait=${rebuild_rc}: $(cat /proc/mdstat)"

    # Expected result 5b: detail state has no degraded flag.
    detail=$(mdadm --detail "${MD}" 2>&1)
    printf '%s\n' "${detail}" | grep -E "^[[:space:]]*State" | grep -qvi "degraded"
    CHECK_RESULT $? 0 0 "array is still degraded: $(printf '%s\n' "${detail}" | grep -E 'State|Active Devices')"

    # Expected result 5c: Active Devices is 2.
    printf '%s\n' "${detail}" | grep -qE "Active Devices[[:space:]]*:[[:space:]]*2"
    CHECK_RESULT $? 0 0 "Active Devices is not 2: $(printf '%s\n' "${detail}" | grep 'Active Devices')"

    # Expected result 6a: reassembly reports both drives.
    umount "${MNT}"
    mdadm --stop "${MD}" >"${TEST_DIR}/stop.log" 2>&1
    mdadm --assemble "${MD}" "${L1}" "${L2}" >"${TEST_DIR}/assemble.log" 2>&1
    assemble_rc=$?
    # Judged on mdadm's structured detail output, not on its English banner.
    assembled_members=$(mdadm --detail "${MD}" 2>/dev/null |
        awk -F: '/Active Devices/ {gsub(/[^0-9]/, "", $2); print $2}')
    test "${assemble_rc}" -eq 0 && test "${assembled_members}" = "2"
    CHECK_RESULT $? 0 0 "reassemble failed, rc=${assemble_rc} active='${assembled_members}': $(cat "${TEST_DIR}/assemble.log")"

    # Expected result 6b: remount succeeds.
    mount -t ext4 "${MD}" "${MNT}"
    remount_rc=$?
    test "${remount_rc}" -eq 0
    CHECK_RESULT $? 0 0 "remount after reassembly failed, rc=${remount_rc}"

    # Expected result 6c: data and md5 match the pre-stop values.
    md5_after=$(md5sum "${MNT}/file.txt" | awk '{print $1}')
    content=$(cat "${MNT}/file.txt")
    test "${content}" = "raid-data" && test "${md5_after}" = "${md5_before}"
    CHECK_RESULT $? 0 0 "data changed after reassembly: md5=${md5_after}/${md5_before} content='${content}'"

    # Expected result 7a: the array is stopped and mdstat has no md0.
    umount "${MNT}"
    mdadm --stop "${MD}" >/dev/null 2>&1
    ! grep -q "md0" /proc/mdstat
    CHECK_RESULT $? 0 0 "md0 is still present in /proc/mdstat: $(cat /proc/mdstat)"

    # Expected result 7b: member superblocks are erased. The judgement is mdadm's
    # exit status (0 = superblock read, non-zero = none found); the positive control
    # is the same probe succeeding before the erase, so "no superblock" cannot also
    # mean "this probe never worked".
    mdadm --examine "${L1}" >"${TEST_DIR}/examine-pre1.log" 2>&1
    presb1_rc=$?
    mdadm --examine "${L2}" >"${TEST_DIR}/examine-pre2.log" 2>&1
    presb2_rc=$?
    mdadm --zero-superblock "${L1}" >"${TEST_DIR}/zero1.log" 2>&1
    zero1_rc=$?
    mdadm --zero-superblock "${L2}" >"${TEST_DIR}/zero2.log" 2>&1
    zero2_rc=$?
    mdadm --examine "${L1}" >"${TEST_DIR}/examine1.log" 2>&1
    examine1_rc=$?
    mdadm --examine "${L2}" >"${TEST_DIR}/examine2.log" 2>&1
    examine2_rc=$?
    test "${presb1_rc}" -eq 0 && test "${presb2_rc}" -eq 0 &&
        test "${zero1_rc}" -eq 0 && test "${zero2_rc}" -eq 0 &&
        test "${examine1_rc}" -ne 0 && test "${examine2_rc}" -ne 0
    CHECK_RESULT $? 0 0 "superblock erase failed: pre-examine=${presb1_rc}/${presb2_rc} zero=${zero1_rc}/${zero2_rc} examine=${examine1_rc}/${examine2_rc}: $(cat "${TEST_DIR}/examine1.log" "${TEST_DIR}/examine2.log")"

    # Expected result 7c: both loop devices are released. `^${L1}:` matches the name
    # losetup prints, so /dev/loop1 is no longer satisfied by /dev/loop10.
    losetup -d "${L1}"
    detach1_rc=$?
    losetup -d "${L2}"
    detach2_rc=$?
    losetup -a >"${TEST_DIR}/losetup.log" 2>&1
    losetup_a_rc=$?
    ! grep -qE "^${L1}:|^${L2}:" "${TEST_DIR}/losetup.log"
    detached_rc=$?
    test "${detach1_rc}" -eq 0 && test "${detach2_rc}" -eq 0 &&
        test "${losetup_a_rc}" -eq 0 && test "${detached_rc}" -eq 0
    CHECK_RESULT $? 0 0 "loop devices are still attached: detach=${detach1_rc}/${detach2_rc} losetup-a=${losetup_a_rc}: $(cat "${TEST_DIR}/losetup.log")"

    # Expected result 7d: image files and mount point are removed. The images must
    # exist before the removal, otherwise `test ! -e` after `rm -rf` is true by
    # construction, because the directory holding them is gone as well.
    imgs_before=$(ls "${TEST_DIR}"/l1.img "${TEST_DIR}"/l2.img 2>/dev/null | wc -l)
    rm -rf "${TEST_DIR}" "${MNT}"
    test "${imgs_before}" -eq 2 && test ! -d "${TEST_DIR}" && test ! -d "${MNT}"
    CHECK_RESULT $? 0 0 "cleanup left artifacts, or the images were already missing before it: images_before=${imgs_before}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if mountpoint -q "${MNT}" 2>/dev/null; then
        umount -l "${MNT}" >/dev/null 2>&1
    fi
    if [ -e "${MD}" ]; then
        mdadm --stop "${MD}" >/dev/null 2>&1
    fi
    for dev in "${L1:-}" "${L2:-}"; do
        [ -n "${dev}" ] || continue
        mdadm --zero-superblock "${dev}" >/dev/null 2>&1
        losetup -d "${dev}" >/dev/null 2>&1
    done
    rm -rf "${TEST_DIR}" "${MNT}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
