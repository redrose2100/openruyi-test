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
# @Desc      :   software RAID0 create, mount, stop and reassemble
# @TC        :   TC-TR-0009-04
# @Upstream  :   testcases/functional/storage-fs/TC-TR-0009-04.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_storage_fs_raid0"
MNT="/mnt/md0"
MD="/dev/md0"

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

    # Expected result 2a: RAID0 is created and mdstat shows active raid0.
    mdadm --create "${MD}" --level=0 --raid-devices=2 --run "${L1}" "${L2}" >"${TEST_DIR}/create.log" 2>&1
    create_rc=$?
    sleep 2
    mdstat=$(cat /proc/mdstat)
    test "${create_rc}" -eq 0 && printf '%s\n' "${mdstat}" | grep -q "md0 : active raid0"
    CHECK_RESULT $? 0 0 "RAID0 creation failed, rc=${create_rc}: ${mdstat}"

    # Expected result 2b: usable capacity is about twice a single member.
    member_sectors=$(blockdev --getsz "${L1}")
    md_sectors=$(cat /sys/block/md0/size)
    awk -v md="${md_sectors}" -v member="${member_sectors}" 'BEGIN {exit !(md > member * 1.9)}'
    CHECK_RESULT $? 0 0 "RAID0 size mismatch: md=${md_sectors} member=${member_sectors}"

    # Expected result 2c: no [U_] member status appears for a non-redundant array.
    ! printf '%s\n' "${mdstat}" | grep -q "\[U_\]"
    CHECK_RESULT $? 0 0 "unexpected degraded member marker in mdstat: ${mdstat}"

    # Expected result 3: ext4, mount, write and md5 all succeed.
    mkfs.ext4 -q -F "${MD}" >"${TEST_DIR}/mkfs.log" 2>&1
    mount -t ext4 "${MD}" "${MNT}"
    mount_rc=$?
    echo "raid0-data" >"${MNT}/file0.txt"
    md5_before=$(md5sum "${MNT}/file0.txt" | awk '{print $1}')
    content=$(cat "${MNT}/file0.txt")
    test "${mount_rc}" -eq 0 && test "${content}" = "raid0-data" && test -n "${md5_before}"
    CHECK_RESULT $? 0 0 "RAID0 filesystem/write failed: mount=${mount_rc} content='${content}' md5='${md5_before}'"

    # Expected result 4a: reassembly reports both drives.
    umount "${MNT}"
    mdadm --stop "${MD}" >"${TEST_DIR}/stop.log" 2>&1
    mdadm --assemble "${MD}" "${L1}" "${L2}" >"${TEST_DIR}/assemble.log" 2>&1
    assemble_rc=$?
    test "${assemble_rc}" -eq 0 && grep -q "has been started with 2 drives" "${TEST_DIR}/assemble.log"
    CHECK_RESULT $? 0 0 "reassemble failed, rc=${assemble_rc}: $(cat "${TEST_DIR}/assemble.log")"

    # Expected result 4b: remount succeeds.
    mount -t ext4 "${MD}" "${MNT}"
    remount_rc=$?
    test "${remount_rc}" -eq 0
    CHECK_RESULT $? 0 0 "remount after reassembly failed, rc=${remount_rc}"

    # Expected result 4c: content and md5 match the pre-stop values.
    md5_after=$(md5sum "${MNT}/file0.txt" | awk '{print $1}')
    content=$(cat "${MNT}/file0.txt")
    test "${content}" = "raid0-data" && test "${md5_after}" = "${md5_before}"
    CHECK_RESULT $? 0 0 "data changed after reassembly: md5=${md5_after}/${md5_before} content='${content}'"

    # Expected result 5a: the array is stopped and mdstat has no md0.
    umount "${MNT}"
    mdadm --stop "${MD}" >/dev/null 2>&1
    ! grep -q "md0" /proc/mdstat
    CHECK_RESULT $? 0 0 "md0 is still present in /proc/mdstat: $(cat /proc/mdstat)"

    # Expected result 5b: member superblocks are erased.
    mdadm --zero-superblock "${L1}" >"${TEST_DIR}/zero1.log" 2>&1
    zero1_rc=$?
    mdadm --zero-superblock "${L2}" >"${TEST_DIR}/zero2.log" 2>&1
    zero2_rc=$?
    examine1=$(mdadm --examine "${L1}" 2>&1)
    examine2=$(mdadm --examine "${L2}" 2>&1)
    test "${zero1_rc}" -eq 0 && test "${zero2_rc}" -eq 0 &&
        printf '%s\n' "${examine1}" | grep -qi "No md superblock detected" &&
        printf '%s\n' "${examine2}" | grep -qi "No md superblock detected"
    CHECK_RESULT $? 0 0 "superblock erase mismatch: zero=${zero1_rc}/${zero2_rc} examine='${examine1}' '${examine2}'"

    # Expected result 5c: both loop devices are released.
    losetup -d "${L1}"
    losetup -d "${L2}"
    losetup -a >"${TEST_DIR}/losetup.log" 2>&1
    ! grep -q "${L1}\|${L2}" "${TEST_DIR}/losetup.log"
    CHECK_RESULT $? 0 0 "loop devices are still attached: $(cat "${TEST_DIR}/losetup.log")"

    # Expected result 5d: image files and mount point are removed.
    rm -rf "${TEST_DIR}" "${MNT}"
    test ! -e "${TEST_DIR}/l1.img" && test ! -e "${TEST_DIR}/l2.img" && test ! -e "${MNT}"
    CHECK_RESULT $? 0 0 "cleanup left artifacts"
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
