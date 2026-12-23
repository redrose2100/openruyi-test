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
# @Desc      :   ext4 create/mount/repair with an injected block bitmap fault
# @TC        :   TC-TR-0009-01
# @Upstream  :   testcases/functional/storage-fs/TC-TR-0009-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_storage_fs_ext4"
MNT="/mnt/ext4"
IMG="${TEST_DIR}/ext4.img"
BASELINE="${TEST_DIR}/baseline"

function mount_ext4() {
    mount -t ext4 "${DEV}" "${MNT}"
}

function collect_baseline() {
    local root=$1
    (cd "${root}" && find . -type f -exec md5sum {} + | sort) >"${BASELINE}.md5"
    (cd "${root}" && find . \( -type d -o -type f -o -type l \) -printf '%p|%y|%m|%u|%l\n' | sort) >"${BASELINE}.attr"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "e2fsprogs util-linux"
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

    # Expected result 2a: mkfs.ext4 succeeds.
    mkfs.ext4 -q -F "${DEV}" >"${TEST_DIR}/mkfs.log" 2>&1
    CHECK_RESULT $? 0 0 "mkfs.ext4 failed: $(tail -n 5 "${TEST_DIR}/mkfs.log")"

    # Expected result 2b: mount, multi-level files and symlink are written.
    mount_ext4
    mount_rc=$?
    write_rc=1
    if [ "${mount_rc}" -eq 0 ]; then
        mkdir -p "${MNT}/level1/level2" &&
            echo "ext4-data" >"${MNT}/file.txt" &&
            echo "other-data" >"${MNT}/other.txt" &&
            ln -s file.txt "${MNT}/link.txt" &&
            echo "nested" >"${MNT}/level1/level2/nested.txt"
        write_rc=$?
    fi
    test "${mount_rc}" -eq 0 && test "${write_rc}" -eq 0 &&
        test "$(readlink "${MNT}/link.txt")" = "file.txt"
    CHECK_RESULT $? 0 0 "ext4 mount/write failed: mount=${mount_rc} write=${write_rc}"

    # Expected result 2c: md5 and attribute baselines are complete.
    collect_baseline "${MNT}"
    baseline_md5=$(wc -l <"${BASELINE}.md5")
    baseline_attr=$(wc -l <"${BASELINE}.attr")
    test "${baseline_md5}" -ge 3 && test "${baseline_attr}" -ge 6 && grep -q "level1/level2" "${BASELINE}.attr"
    CHECK_RESULT $? 0 0 "baseline incomplete: md5=${baseline_md5} attr=${baseline_attr}"

    # Expected result 3: remount keeps md5, attributes and file content.
    umount "${MNT}"
    mount_ext4
    remount_rc=$?
    (cd "${MNT}" && find . -type f -exec md5sum {} + | sort) >"${TEST_DIR}/after.md5"
    (cd "${MNT}" && find . \( -type d -o -type f -o -type l \) -printf '%p|%y|%m|%u|%l\n' | sort) >"${TEST_DIR}/after.attr"
    diff -q "${BASELINE}.md5" "${TEST_DIR}/after.md5" >/dev/null
    md5_rc=$?
    diff -q "${BASELINE}.attr" "${TEST_DIR}/after.attr" >/dev/null
    attr_rc=$?
    content=$(cat "${MNT}/file.txt")
    test "${remount_rc}" -eq 0 && test "${md5_rc}" -eq 0 && test "${attr_rc}" -eq 0 && test "${content}" = "ext4-data"
    CHECK_RESULT $? 0 0 "remount mismatch: remount=${remount_rc} md5=${md5_rc} attr=${attr_rc} content='${content}'"

    # Expected result 4: e2fsck -fn completes all phases and exits 0.
    umount "${MNT}"
    e2fsck -fn "${DEV}" >"${TEST_DIR}/fsck-clean.log" 2>&1
    fsck_clean_rc=$?
    # The rc is the judgement. The second conjunct used to be `! grep -q "\?"`,
    # where `\?` in a BRE matches a literal '?', a character a clean -n run never
    # prints: it was true no matter what e2fsck did.
    test "${fsck_clean_rc}" -eq 0
    CHECK_RESULT $? 0 0 "e2fsck -fn on a clean fs failed, rc=${fsck_clean_rc}: $(tail -n 10 "${TEST_DIR}/fsck-clean.log")"

    # Expected result 5: freeing a used block is detected and not repaired by -n.
    # debugfs prints the block followed by a space (`block=33280 ` in 179), and
    # `grep -q -- "33280 "` cannot match the fsck line `+33280`. Taking the first
    # awk field drops it; `${block// /}` would only remove one of them.
    block=$(debugfs -R 'blocks file.txt' "${DEV}" 2>/dev/null | awk 'NR==1{print $1}')
    test -n "${block}" || {
        LOG_ERROR "cannot resolve the block of file.txt"
        exit 1
    }
    debugfs -w -R "freeb ${block}" "${DEV}" >"${TEST_DIR}/freeb.log" 2>&1
    e2fsck -fn "${DEV}" >"${TEST_DIR}/fsck-bad.log" 2>&1
    fsck_bad_rc=$?
    test "${fsck_bad_rc}" -ne 0 && grep -q "Block bitmap differences" "${TEST_DIR}/fsck-bad.log" &&
        grep -q -- "${block}" "${TEST_DIR}/fsck-bad.log"
    CHECK_RESULT $? 0 0 "block bitmap fault not detected, rc=${fsck_bad_rc} block='${block}': $(grep -A3 'Block bitmap' "${TEST_DIR}/fsck-bad.log")"

    # Expected result 6a: e2fsck -fy corrects the injected fault and reports it through
    # its exit status: 0 = nothing to fix, 1 = errors corrected, >1 = e2fsck gave up.
    # The old check grepped the English banner and never judged the rc, so a fsck that
    # exited 2/4 or 8 on a damaged fs could still turn green off the message alone.
    e2fsck -fy "${DEV}" >"${TEST_DIR}/fsck-fix.log" 2>&1
    fsck_fix_rc=$?
    LOG_INFO "e2fsck -fy rc=${fsck_fix_rc}: $(tail -n 10 "${TEST_DIR}/fsck-fix.log")"
    test "${fsck_fix_rc}" -eq 1
    CHECK_RESULT $? 0 0 "e2fsck -fy did not report corrected errors, rc=${fsck_fix_rc} (1 = errors corrected, 0 = nothing to fix, >1 = e2fsck failed): $(tail -n 10 "${TEST_DIR}/fsck-fix.log")"

    # Expected result 6b: after repair data and attributes still match the baseline.
    mount -t ext4 "${DEV}" "${MNT}"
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

    # Expected result 6c: filesystem state is clean.
    fs_state=$(dumpe2fs -h "${DEV}" 2>/dev/null | grep -i "^Filesystem state" | head -n 1)
    printf '%s\n' "${fs_state}" | grep -qi "clean"
    CHECK_RESULT $? 0 0 "filesystem state is not clean: '${fs_state}'"

    # Expected result 6d: a second check finds nothing to repair.
    e2fsck -fn "${DEV}" >"${TEST_DIR}/fsck-after.log" 2>&1
    CHECK_RESULT $? 0 0 "post-repair e2fsck -fn failed: $(tail -n 10 "${TEST_DIR}/fsck-after.log")"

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
