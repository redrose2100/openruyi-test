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
# @Desc      :   software RAID5 degrade, rebuild and reassemble
# @TC        :   TC-TR-0009-06
# @Upstream  :   testcases/functional/storage-fs/TC-TR-0009-06.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_storage_fs_raid5"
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
    for n in 1 2 3; do
        dd if=/dev/zero of="${TEST_DIR}/l${n}.img" bs=1M count=600 status=none
    done
    L1=$(losetup --find --show "${TEST_DIR}/l1.img")
    L2=$(losetup --find --show "${TEST_DIR}/l2.img")
    L3=$(losetup --find --show "${TEST_DIR}/l3.img")
    if [ -z "${L1}" ] || [ -z "${L2}" ] || [ -z "${L3}" ]; then
        LOG_ERROR "failed to create loop devices"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: all three loop member devices exist.
    test -b "${L1}" && test -b "${L2}" && test -b "${L3}"
    CHECK_RESULT $? 0 0 "loop members invalid: '${L1}' '${L2}' '${L3}'"

    # Expected result 2: RAID5 is created and reaches [3/3] [UUU].
    mdadm --create "${MD}" --level=5 --raid-devices=3 --run "${L1}" "${L2}" "${L3}" >"${TEST_DIR}/create.log" 2>&1
    create_rc=$?
    wait_mdstat '\[3/3\] \[UUU\]'
    wait_rc=$?
    test "${create_rc}" -eq 0 && test "${wait_rc}" -eq 0
    CHECK_RESULT $? 0 0 "RAID5 initialisation failed: create=${create_rc} wait=${wait_rc}: $(cat /proc/mdstat)"

    # Expected result 3: ext4, mount, write and md5 all succeed.
    mkfs.ext4 -q -F "${MD}" >"${TEST_DIR}/mkfs.log" 2>&1
    mount -t ext4 "${MD}" "${MNT}"
    mount_rc=$?
    echo "raid5-data" >"${MNT}/file5.txt"
    md5_before=$(md5sum "${MNT}/file5.txt" | awk '{print $1}')
    content=$(cat "${MNT}/file5.txt")
    test "${mount_rc}" -eq 0 && test "${content}" = "raid5-data" && test -n "${md5_before}"
    CHECK_RESULT $? 0 0 "RAID5 filesystem/write failed: mount=${mount_rc} content='${content}'"

    # Expected result 4: after failing one member the array is [U_U] and data is readable.
    mdadm "${MD}" --fail "${L2}" >"${TEST_DIR}/fail.log" 2>&1
    fail_rc=$?
    mdadm "${MD}" --remove "${L2}" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    sleep 2
    degraded_stat=$(cat /proc/mdstat)
    content=$(cat "${MNT}/file5.txt")
    test "${fail_rc}" -eq 0 && test "${remove_rc}" -eq 0 &&
        printf '%s\n' "${degraded_stat}" | grep -q "\[U_U\]" && test "${content}" = "raid5-data"
    CHECK_RESULT $? 0 0 "degraded state mismatch: fail=${fail_rc} remove=${remove_rc} content='${content}': ${degraded_stat}"

    # Expected result 5a: rebuild restores [3/3] [UUU].
    mdadm --zero-superblock "${L2}" >"${TEST_DIR}/zero.log" 2>&1
    zero_rc=$?
    mdadm "${MD}" --add "${L2}" >"${TEST_DIR}/add.log" 2>&1
    add_rc=$?
    wait_mdstat '\[3/3\] \[UUU\]'
    rebuild_rc=$?
    test "${zero_rc}" -eq 0 && test "${add_rc}" -eq 0 && test "${rebuild_rc}" -eq 0
    CHECK_RESULT $? 0 0 "rebuild did not reach [UUU]: zero=${zero_rc} add=${add_rc} wait=${rebuild_rc}: $(cat /proc/mdstat)"

    # Expected result 5b: detail state has no degraded flag.
    detail=$(mdadm --detail "${MD}" 2>&1)
    printf '%s\n' "${detail}" | grep -E "^[[:space:]]*State" | grep -qvi "degraded"
    CHECK_RESULT $? 0 0 "array is still degraded: $(printf '%s\n' "${detail}" | grep -E 'State|Active Devices')"

    # Expected result 5c: Active Devices is 3.
    printf '%s\n' "${detail}" | grep -qE "Active Devices[[:space:]]*:[[:space:]]*3"
    CHECK_RESULT $? 0 0 "Active Devices is not 3: $(printf '%s\n' "${detail}" | grep 'Active Devices')"

    # Expected result 6a: reassembly reports three drives.
    umount "${MNT}"
    mdadm --stop "${MD}" >"${TEST_DIR}/stop.log" 2>&1
    mdadm --assemble "${MD}" "${L1}" "${L2}" "${L3}" >"${TEST_DIR}/assemble.log" 2>&1
    assemble_rc=$?
    test "${assemble_rc}" -eq 0 && grep -q "has been started with 3 drives" "${TEST_DIR}/assemble.log"
    CHECK_RESULT $? 0 0 "reassemble failed, rc=${assemble_rc}: $(cat "${TEST_DIR}/assemble.log")"

    # Expected result 6b: remount succeeds.
    mount -t ext4 "${MD}" "${MNT}"
    remount_rc=$?
    test "${remount_rc}" -eq 0
    CHECK_RESULT $? 0 0 "remount after reassembly failed, rc=${remount_rc}"

    # Expected result 6c: data and md5 match the pre-stop values.
    md5_after=$(md5sum "${MNT}/file5.txt" | awk '{print $1}')
    content=$(cat "${MNT}/file5.txt")
    test "${content}" = "raid5-data" && test "${md5_after}" = "${md5_before}"
    CHECK_RESULT $? 0 0 "data changed after reassembly: md5=${md5_after}/${md5_before} content='${content}'"

    # Expected result 7a: the array is stopped and mdstat has no md0.
    umount "${MNT}"
    mdadm --stop "${MD}" >/dev/null 2>&1
    ! grep -q "md0" /proc/mdstat
    CHECK_RESULT $? 0 0 "md0 is still present in /proc/mdstat: $(cat /proc/mdstat)"

    # Expected result 7b: member superblocks are erased.
    mdadm --zero-superblock "${L1}" >/dev/null 2>&1
    mdadm --zero-superblock "${L2}" >/dev/null 2>&1
    mdadm --zero-superblock "${L3}" >/dev/null 2>&1
    erased=0
    for dev in "${L1}" "${L2}" "${L3}"; do
        mdadm --examine "${dev}" 2>&1 | grep -qi "No md superblock detected" || erased=1
    done
    test "${erased}" -eq 0
    CHECK_RESULT $? 0 0 "superblock erase failed on at least one member"

    # Expected result 7c: all loop devices are released.
    losetup -d "${L1}"
    losetup -d "${L2}"
    losetup -d "${L3}"
    losetup -a >"${TEST_DIR}/losetup.log" 2>&1
    ! grep -qE "${L1}|${L2}|${L3}" "${TEST_DIR}/losetup.log"
    CHECK_RESULT $? 0 0 "loop devices are still attached"

    # Expected result 7d: image files and mount point are removed.
    rm -rf "${TEST_DIR}" "${MNT}"
    test ! -e "${TEST_DIR}/l1.img" && test ! -e "${TEST_DIR}/l2.img" &&
        test ! -e "${TEST_DIR}/l3.img" && test ! -e "${MNT}"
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
    for dev in "${L1:-}" "${L2:-}" "${L3:-}"; do
        [ -n "${dev}" ] || continue
        mdadm --zero-superblock "${dev}" >/dev/null 2>&1
        losetup -d "${dev}" >/dev/null 2>&1
    done
    rm -rf "${TEST_DIR}" "${MNT}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
