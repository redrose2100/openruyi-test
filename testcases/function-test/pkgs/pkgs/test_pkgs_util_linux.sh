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
# @Desc      :   util-linux device, data and permission commands
# @TC        :   TC-TR-0015-05
# @Upstream  :   testcases/functional/pkgs/TC-TR-0015-05.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_pkgs_util_linux"
VFAT_MNT="/mnt/ruyi-vfat"
MOUNT_TARGET="/mnt/ruyi-util-test"
TEST_USER="openruyi"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "util-linux dosfstools"
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    CHECK_RESULT "$(command -v column >/dev/null 2>&1; echo $?)" 0 0 "column is not available but this case uses it"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${MOUNT_TARGET}"
    # This case must judge vfat handling on a device it created itself. A vfat
    # filesystem that the image already has mounted (ESP, boot partition, ...) would
    # satisfy `findmnt -t vfat` without this case mounting anything, so the old
    # "reuse an existing vfat mount" branch is gone: every step below is checked.
    dd if=/dev/zero of="${TEST_DIR}/vfat.img" bs=1M count=16 >"${TEST_DIR}/dd.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "cannot create the 16M image: $(tail -n 3 "${TEST_DIR}/dd.log")"
        exit 1
    fi
    mkfs.vfat "${TEST_DIR}/vfat.img" >"${TEST_DIR}/mkfs-vfat.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "mkfs.vfat failed on the test image: $(tail -n 3 "${TEST_DIR}/mkfs-vfat.log")"
        exit 1
    fi
    mkdir -p "${VFAT_MNT}"
    VFAT_LOOP=$(losetup --find --show "${TEST_DIR}/vfat.img" 2>"${TEST_DIR}/losetup.log")
    if [ -z "${VFAT_LOOP}" ] || [ ! -b "${VFAT_LOOP}" ]; then
        LOG_ERROR "losetup did not attach the test image: '${VFAT_LOOP}': $(cat "${TEST_DIR}/losetup.log")"
        exit 1
    fi
    mount -t vfat "${VFAT_LOOP}" "${VFAT_MNT}" >"${TEST_DIR}/mount-vfat.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "cannot mount the test vfat device ${VFAT_LOOP} on ${VFAT_MNT}: $(tail -n 3 "${TEST_DIR}/mount-vfat.log")"
        exit 1
    fi
    touch "${TEST_DIR}/vfat_created"
    if ! id -u "${TEST_USER}" >/dev/null 2>&1; then
        # openruyi is the image's default user; its absence is a product defect.
        LOG_ERROR "the default user ${TEST_USER} is missing: the permission check cannot run"
        exit 1
    fi
    if ! command -v runuser >/dev/null 2>&1; then
        LOG_ERROR "runuser is missing from util-linux, which this case tests"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: package version plus all ten commands exist.
    rpm -q util-linux >"${TEST_DIR}/version.log" 2>&1
    version_rc=$?
    missing=""
    for cmd in lsblk findmnt blkid lscpu hexdump column flock fallocate mount umount; do
        command -v "${cmd}" >/dev/null 2>&1 || missing="${missing} ${cmd}"
    done
    test "${version_rc}" -eq 0 && test -z "${missing}"
    CHECK_RESULT $? 0 0 "util-linux version rc=${version_rc}, missing commands:${missing}"

    # Expected result 2: lscpu, lsblk and findmnt report system information and exit 0.
    lscpu >"${TEST_DIR}/lscpu.log" 2>&1; lscpu_rc=$?
    lsblk -dno NAME >"${TEST_DIR}/lsblk.log" 2>&1; lsblk_rc=$?
    findmnt -n -o SOURCE,TARGET,FSTYPE / >"${TEST_DIR}/findmnt-root.log" 2>&1; findmnt_rc=$?
    test "${lscpu_rc}" -eq 0 && grep -q "Architecture" "${TEST_DIR}/lscpu.log" &&
        grep -q "Byte Order" "${TEST_DIR}/lscpu.log" && grep -q "CPU(s)" "${TEST_DIR}/lscpu.log" &&
        test "${lsblk_rc}" -eq 0 && test -s "${TEST_DIR}/lsblk.log" &&
        test "${findmnt_rc}" -eq 0 && grep -q " / " "${TEST_DIR}/findmnt-root.log"
    CHECK_RESULT $? 0 0 "lscpu/lsblk/findmnt failed: ${lscpu_rc}/${lsblk_rc}/${findmnt_rc}"

    # Expected result 3: blkid lists device attributes and findmnt shows the vfat mount.
    vfat_type=$(blkid -s TYPE -o value "${VFAT_LOOP}" 2>"${TEST_DIR}/blkid.log"); blkid_rc=$?
    vfat_uuid=$(blkid -s UUID -o value "${VFAT_LOOP}" 2>>"${TEST_DIR}/blkid.log")
    findmnt -n -S "${VFAT_LOOP}" -o FSTYPE,TARGET >"${TEST_DIR}/findmnt-vfat.log" 2>&1; vfat_rc=$?
    # findmnt is pinned to the loop device this case created, so a pre-existing
    # vfat mount elsewhere on the image cannot satisfy this assertion.
    test "${blkid_rc}" -eq 0 && test "${vfat_type}" = "vfat" && test -n "${vfat_uuid}" &&
        test "${vfat_rc}" -eq 0 && grep -q "vfat" "${TEST_DIR}/findmnt-vfat.log" &&
        grep -qF "${VFAT_MNT}" "${TEST_DIR}/findmnt-vfat.log"
    CHECK_RESULT $? 0 0 "blkid/findmnt vfat failed on ${VFAT_LOOP}: type='${vfat_type}' uuid='${vfat_uuid}' rc=${blkid_rc}/${vfat_rc}: $(cat "${TEST_DIR}/findmnt-vfat.log")"

    # Expected result 4: hexdump, column and fallocate produce the expected output/allocation.
    printf 'abc\n' >"${TEST_DIR}/hex.txt"
    hexdump -C "${TEST_DIR}/hex.txt" >"${TEST_DIR}/hexdump.log" 2>&1
    printf 'a b\nccc dd\n' | column -t >"${TEST_DIR}/column.log" 2>&1
    fallocate -l 1M "${TEST_DIR}/alloc.bin" >"${TEST_DIR}/fallocate.log" 2>&1; fallocate_rc=$?
    alloc_size=$(stat -c '%s' "${TEST_DIR}/alloc.bin" 2>/dev/null)
    alloc_blocks=$(stat -c '%b' "${TEST_DIR}/alloc.bin" 2>/dev/null)
    grep -q "00000000  61 62 63 0a" "${TEST_DIR}/hexdump.log" &&
        grep -qE '^a +b$' "${TEST_DIR}/column.log" &&
        test "${fallocate_rc}" -eq 0 && test "${alloc_size}" = "1048576" && test "${alloc_blocks}" -gt 0
    CHECK_RESULT $? 0 0 "hexdump/column/fallocate mismatch: rc=${fallocate_rc} size=${alloc_size} blocks=${alloc_blocks}"

    # Expected result 5: the first flock succeeds and a second exclusive lock fails.
    lock_file="${TEST_DIR}/lockfile"
    holder_ready="${TEST_DIR}/holder-ready"
    touch "${lock_file}"
    rm -f "${holder_ready}"
    flock -n "${lock_file}" -c true
    first_lock_rc=$?
    # The holder touches a marker only after it owns the lock, so the second attempt
    # is not racing a fixed sleep.
    flock "${lock_file}" -c "touch '${holder_ready}'; sleep 5" &
    holder_pid=$!
    waited=0
    while [ ! -e "${holder_ready}" ] && [ "${waited}" -lt 5 ]; do
        sleep 0.2
        waited=$((waited + 1))
    done
    flock -n "${lock_file}" -c true
    second_lock_rc=$?
    holder_started=0
    [ -e "${holder_ready}" ] && holder_started=1
    wait "${holder_pid}" 2>/dev/null
    test "${first_lock_rc}" -eq 0 && test "${holder_started}" -eq 1 && test "${second_lock_rc}" -ne 0
    CHECK_RESULT $? 0 0 "flock exclusivity mismatch: first=${first_lock_rc} holder_started=${holder_started} second=${second_lock_rc}"

    # Expected result 6: the intent is "a non-root user cannot mount or umount".
    # The measured exit codes on this image are mount=32 and umount=1 (not 32 as
    # previously assumed), so the assertion judges rejection by non-zero plus the
    # absence of a mount, not by an exact code; the logs are recorded below.
    # Positive control: root can mount on this very target, so a later non-zero
    # mount from the restricted user means "privilege refused", not "bad target".
    mount -t tmpfs tmpfs "${MOUNT_TARGET}" >"${TEST_DIR}/root-mount.log" 2>&1
    root_mount_rc=$?
    if [ "${root_mount_rc}" -eq 0 ]; then
        umount "${MOUNT_TARGET}" >"${TEST_DIR}/root-umount.log" 2>&1
    fi
    runuser -u "${TEST_USER}" -- mount -t tmpfs tmpfs "${MOUNT_TARGET}" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    runuser -u "${TEST_USER}" -- umount "${MOUNT_TARGET}" >"${TEST_DIR}/umount.log" 2>&1
    umount_rc=$?
    mounted_now=$(findmnt -n "${MOUNT_TARGET}" 2>/dev/null)
    test "${root_mount_rc}" -eq 0 && test -d "${MOUNT_TARGET}" &&
        test "${mount_rc}" -ne 0 && test "${umount_rc}" -ne 0 && test -z "${mounted_now}"
    CHECK_RESULT $? 0 0 "non-root mount/umount was not rejected (root control rc=${root_mount_rc}): mount=${mount_rc} umount=${umount_rc} mounted='${mounted_now}'"
    LOG_INFO "runuser identity: $(runuser -u "${TEST_USER}" -- id 2>&1)"
    LOG_INFO "mount.log: $(cat "${TEST_DIR}/mount.log" 2>/dev/null)"
    LOG_INFO "umount.log: $(cat "${TEST_DIR}/umount.log" 2>/dev/null)"

    # Expected result 7: test files and temporary mounts are removed.
    if [ -f "${TEST_DIR}/vfat_created" ]; then
        umount "${VFAT_MNT}"
        vfat_unmount_rc=$?
        losetup -d "${VFAT_LOOP}"
        rmdir "${VFAT_MNT}"
    else
        vfat_unmount_rc=0
    fi
    rm -rf "${TEST_DIR}"
    rmdir "${MOUNT_TARGET}" 2>/dev/null
    test "${vfat_unmount_rc}" -eq 0 && test ! -e "${TEST_DIR}" && test ! -e "${VFAT_MNT}"
    CHECK_RESULT $? 0 0 "cleanup failed: vfat_umount=${vfat_unmount_rc}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${VFAT_MNT:-}" ] && mountpoint -q "${VFAT_MNT}" 2>/dev/null; then
        umount "${VFAT_MNT}" >/dev/null 2>&1
    fi
    if [ -n "${VFAT_LOOP:-}" ]; then
        losetup -d "${VFAT_LOOP}" >/dev/null 2>&1
    fi
    rmdir "${VFAT_MNT}" >/dev/null 2>&1
    rmdir "${MOUNT_TARGET}" >/dev/null 2>&1
    # Restore failures are failures: a loop device left attached or a mount left
    # behind changes the machine for every later case.
    restore_rc=0
    if [ -n "${VFAT_LOOP:-}" ] && losetup "${VFAT_LOOP}" >/dev/null 2>&1; then
        LOG_ERROR "loop device ${VFAT_LOOP} is still attached after cleanup"
        restore_rc=1
    fi
    if mountpoint -q "${VFAT_MNT}" 2>/dev/null; then
        LOG_ERROR "${VFAT_MNT} is still mounted after cleanup"
        restore_rc=1
    fi
    rm -rf "${TEST_DIR}" "${VFAT_MNT}" "${MOUNT_TARGET}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
    if [ "${restore_rc}" -ne 0 ]; then
        exit "${restore_rc}"
    fi
}

main "$@"
