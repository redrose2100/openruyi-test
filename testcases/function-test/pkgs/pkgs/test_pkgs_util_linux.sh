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
    if [ -z "$(findmnt -t vfat -n -o TARGET 2>/dev/null)" ]; then
        dd if=/dev/zero of="${TEST_DIR}/vfat.img" bs=1M count=16 >/dev/null 2>&1
        mkfs.vfat "${TEST_DIR}/vfat.img" >/dev/null 2>&1
        mkdir -p "${VFAT_MNT}"
        VFAT_LOOP=$(losetup --find --show "${TEST_DIR}/vfat.img")
        mount -t vfat "${VFAT_LOOP}" "${VFAT_MNT}"
        touch "${TEST_DIR}/vfat_created"
    fi
    if ! id -u "${TEST_USER}" >/dev/null 2>&1 || ! command -v runuser >/dev/null 2>&1; then
        LOG_WARN "skip: user ${TEST_USER} or runuser is unavailable for the permission check"
        exit 255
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
    blkid >"${TEST_DIR}/blkid.log" 2>&1; blkid_rc=$?
    findmnt -t vfat >"${TEST_DIR}/findmnt-vfat.log" 2>&1; vfat_rc=$?
    test "${blkid_rc}" -eq 0 && grep -q "TYPE=" "${TEST_DIR}/blkid.log" && grep -q "UUID=" "${TEST_DIR}/blkid.log" &&
        test "${vfat_rc}" -eq 0 && grep -q "vfat" "${TEST_DIR}/findmnt-vfat.log"
    CHECK_RESULT $? 0 0 "blkid/findmnt vfat failed: ${blkid_rc}/${vfat_rc}"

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
    touch "${lock_file}"
    flock -n "${lock_file}" -c true
    first_lock_rc=$?
    flock "${lock_file}" -c 'sleep 5' &
    holder_pid=$!
    sleep 1
    flock -n "${lock_file}" -c true
    second_lock_rc=$?
    wait "${holder_pid}" 2>/dev/null
    test "${first_lock_rc}" -eq 0 && test "${second_lock_rc}" -ne 0
    CHECK_RESULT $? 0 0 "flock exclusivity mismatch: first=${first_lock_rc} second=${second_lock_rc}"

    # Expected result 6: the intent is "a non-root user cannot mount or umount".
    # The measured exit codes on this image are mount=32 and umount=1 (not 32 as
    # previously assumed), so the assertion judges rejection by non-zero plus the
    # absence of a mount, not by an exact code; the logs are recorded below.
    runuser -u "${TEST_USER}" -- mount -t tmpfs tmpfs "${MOUNT_TARGET}" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    runuser -u "${TEST_USER}" -- umount "${MOUNT_TARGET}" >"${TEST_DIR}/umount.log" 2>&1
    umount_rc=$?
    mounted_now=$(findmnt -n "${MOUNT_TARGET}" 2>/dev/null)
    test -d "${MOUNT_TARGET}" &&
        test "${mount_rc}" -ne 0 && test "${umount_rc}" -ne 0 && test -z "${mounted_now}"
    CHECK_RESULT $? 0 0 "non-root mount/umount was not rejected: mount=${mount_rc} umount=${umount_rc} mounted='${mounted_now}'"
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
    rm -rf "${TEST_DIR}" "${VFAT_MNT}" "${MOUNT_TARGET}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
