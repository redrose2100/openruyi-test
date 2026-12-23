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
# @Desc      :   XFS create/mount/repair with an injected fdblocks fault
# @TC        :   TC-TR-0009-02
# @Upstream  :   testcases/functional/storage-fs/TC-TR-0009-02.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_storage_fs_xfs"
MNT="/mnt/xfs"
IMG="${TEST_DIR}/xfs.img"
BASELINE="${TEST_DIR}/baseline"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "xfsprogs util-linux"
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${MNT}"
    dd if=/dev/zero of="${IMG}" bs=1M count=512 status=none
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

    # Expected result 2a: mkfs.xfs succeeds.
    mkfs.xfs -f "${DEV}" >"${TEST_DIR}/mkfs.log" 2>&1
    CHECK_RESULT $? 0 0 "mkfs.xfs failed: $(tail -n 5 "${TEST_DIR}/mkfs.log")"

    # Expected result 2b: mount, files and symlink are written.
    mount -t xfs "${DEV}" "${MNT}"
    mount_rc=$?
    write_rc=1
    if [ "${mount_rc}" -eq 0 ]; then
        mkdir -p "${MNT}/level1/level2" &&
            echo "xfs-data" >"${MNT}/file.txt" &&
            echo "other-data" >"${MNT}/other.txt" &&
            ln -s file.txt "${MNT}/link.txt" &&
            echo "nested" >"${MNT}/level1/level2/nested.txt"
        write_rc=$?
    fi
    test "${mount_rc}" -eq 0 && test "${write_rc}" -eq 0 &&
        test "$(readlink "${MNT}/link.txt")" = "file.txt"
    CHECK_RESULT $? 0 0 "xfs mount/write failed: mount=${mount_rc} write=${write_rc}"

    # Expected result 2c: md5 and attribute baselines are complete.
    (cd "${MNT}" && find . -type f -exec md5sum {} + | sort) >"${BASELINE}.md5"
    (cd "${MNT}" && find . \( -type d -o -type f -o -type l \) -printf '%p|%y|%m|%u|%l\n' | sort) >"${BASELINE}.attr"
    baseline_md5=$(wc -l <"${BASELINE}.md5")
    baseline_attr=$(wc -l <"${BASELINE}.attr")
    test "${baseline_md5}" -ge 3 && test "${baseline_attr}" -ge 6 && grep -q "level1/level2" "${BASELINE}.attr"
    CHECK_RESULT $? 0 0 "baseline incomplete: md5=${baseline_md5} attr=${baseline_attr}"

    # Expected result 3: remount keeps md5, attributes and file content.
    umount "${MNT}"
    mount -t xfs "${DEV}" "${MNT}"
    remount_rc=$?
    (cd "${MNT}" && find . -type f -exec md5sum {} + | sort) >"${TEST_DIR}/after.md5"
    (cd "${MNT}" && find . \( -type d -o -type f -o -type l \) -printf '%p|%y|%m|%u|%l\n' | sort) >"${TEST_DIR}/after.attr"
    diff -q "${BASELINE}.md5" "${TEST_DIR}/after.md5" >/dev/null
    md5_rc=$?
    diff -q "${BASELINE}.attr" "${TEST_DIR}/after.attr" >/dev/null
    attr_rc=$?
    content=$(cat "${MNT}/file.txt")
    test "${remount_rc}" -eq 0 && test "${md5_rc}" -eq 0 && test "${attr_rc}" -eq 0 && test "${content}" = "xfs-data"
    CHECK_RESULT $? 0 0 "remount mismatch: remount=${remount_rc} md5=${md5_rc} attr=${attr_rc} content='${content}'"

    # Expected result 4: xfs_repair -n on a clean filesystem exits 0 without corruption reports.
    umount "${MNT}"
    xfs_repair -n "${DEV}" >"${TEST_DIR}/repair-clean.log" 2>&1
    repair_clean_rc=$?
    test "${repair_clean_rc}" -eq 0 && ! grep -qiE "corrupt|bad" "${TEST_DIR}/repair-clean.log"
    CHECK_RESULT $? 0 0 "xfs_repair -n on a clean fs failed, rc=${repair_clean_rc}: $(tail -n 10 "${TEST_DIR}/repair-clean.log")"

    # Expected result 5: the fdblocks fault is detected and not repaired by -n. The
    # judgement is the on-disk counter (it really became 0) plus xfs_repair's exit
    # status; the old check required the exact English sentence "sb_fdblocks 0,
    # counted N", which xfsprogs is free to reword.
    fdblocks_before=$(xfs_db -r -c 'sb 0' -c 'print fdblocks' "${DEV}" 2>/dev/null | tr -dc '0-9')
    xfs_db -x -c 'sb 0' -c 'write fdblocks 0' "${DEV}" >"${TEST_DIR}/inject.log" 2>&1
    inject_rc=$?
    fdblocks_after=$(xfs_db -r -c 'sb 0' -c 'print fdblocks' "${DEV}" 2>/dev/null | tr -dc '0-9')
    xfs_repair -n "${DEV}" >"${TEST_DIR}/repair-bad.log" 2>&1
    repair_bad_rc=$?
    LOG_INFO "xfs_repair -n after the fault: rc=${repair_bad_rc}, markers: $(grep -E 'sb_fdblocks|fatal' "${TEST_DIR}/repair-bad.log" | tail -n 3)"
    test -n "${fdblocks_before}" && test "${fdblocks_before}" -gt 0 &&
        test "${inject_rc}" -eq 0 && test "${fdblocks_after}" = "0" && test "${repair_bad_rc}" -ne 0
    CHECK_RESULT $? 0 0 "fdblocks fault not detected: before='${fdblocks_before}' after='${fdblocks_after}' inject=${inject_rc} repair=${repair_bad_rc}: $(grep -E 'sb_fdblocks|fatal' "${TEST_DIR}/repair-bad.log" | tail -n 3)"

    # Expected result 6a: xfs_repair fixes the filesystem without error.
    xfs_repair "${DEV}" >"${TEST_DIR}/repair-fix.log" 2>&1
    fix_rc=$?
    test "${fix_rc}" -eq 0
    CHECK_RESULT $? 0 0 "xfs_repair failed, rc=${fix_rc}: $(tail -n 10 "${TEST_DIR}/repair-fix.log")"

    # Expected result 6b: after repair data and attributes still match the baseline.
    mount -t xfs "${DEV}" "${MNT}"
    repaired_mount_rc=$?
    (cd "${MNT}" && find . -type f -exec md5sum {} + | sort) >"${TEST_DIR}/repaired.md5"
    (cd "${MNT}" && find . \( -type d -o -type f -o -type l \) -printf '%p|%y|%m|%u|%l\n' | sort) >"${TEST_DIR}/repaired.attr"
    diff -q "${BASELINE}.md5" "${TEST_DIR}/repaired.md5" >/dev/null
    md5_rc=$?
    diff -q "${BASELINE}.attr" "${TEST_DIR}/repaired.attr" >/dev/null
    attr_rc=$?
    umount "${MNT}"
    test "${repaired_mount_rc}" -eq 0 && test "${md5_rc}" -eq 0 && test "${attr_rc}" -eq 0
    CHECK_RESULT $? 0 0 "repaired data mismatch: mount=${repaired_mount_rc} md5=${md5_rc} attr=${attr_rc}"

    # Expected result 6c: a second repair check finds nothing to repair.
    xfs_repair -n "${DEV}" >"${TEST_DIR}/repair-after.log" 2>&1
    CHECK_RESULT $? 0 0 "post-repair xfs_repair -n failed: $(tail -n 10 "${TEST_DIR}/repair-after.log")"

    # Expected result 7a: the mount point is unmounted.
    mounted_now=$(findmnt -n "${MNT}" 2>/dev/null)
    test -z "${mounted_now}"
    CHECK_RESULT $? 0 0 "mount point ${MNT} is still mounted: ${mounted_now}"

    # Expected result 7b: the loop device is released. The release happens first:
    # as written before, this assertion sat above `losetup -d` and could only pass
    # if something else had detached the device, which is not what the case claims.
    losetup -d "${DEV}"
    detach_rc=$?
    losetup -a >"${TEST_DIR}/losetup.log" 2>&1
    # An exact NAME match: `grep -q "${DEV}"` would also accept /dev/loop30 when
    # the case uses /dev/loop3, so a busy loop device left by another test read as released.
    ! grep -qE "^${DEV}:" "${TEST_DIR}/losetup.log"

    detached_rc=$?
    test "${detach_rc}" -eq 0 && test "${detached_rc}" -eq 0
    CHECK_RESULT $? 0 0 "loop device ${DEV} is still attached: detach_rc=${detach_rc}: $(grep "${DEV}" "${TEST_DIR}/losetup.log")"

    # Expected result 7c: image, mount point and baseline files are removed. All three
    # must exist before the removal: `test ! -e` after `rm -rf` of their parents is
    # true by construction, so the old check could not fail.
    artifacts_before=$(ls -d "${IMG}" "${BASELINE}.md5" "${MNT}" 2>/dev/null | wc -l)
    rm -rf "${TEST_DIR}" "${MNT}"
    test "${artifacts_before}" -eq 3 && test ! -d "${TEST_DIR}" && test ! -d "${MNT}"
    CHECK_RESULT $? 0 0 "cleanup left artifacts, or they were already missing before it: artifacts_before=${artifacts_before} (image, baseline md5, mount point)"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if mountpoint -q "${MNT}" 2>/dev/null; then
        umount -l "${MNT}" >/dev/null 2>&1
    fi
    if [ -n "${DEV:-}" ]; then
        losetup -d "${DEV}" >/dev/null 2>&1
    fi
    rm -rf "${TEST_DIR}" "${MNT}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
