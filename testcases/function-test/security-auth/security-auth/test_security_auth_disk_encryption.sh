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
# @Desc      :   LUKS2 volume unlock with primary and backup keys
# @TC        :   TC-TR-0013-06
# @Upstream  :   testcases/functional/security-auth/TC-TR-0013-06.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_security_auth_luks"
MNT="/mnt/luks-test"
IMG="${TEST_DIR}/luks.img"
MAPPER="/dev/mapper/luks-test"
MAIN_KEY="${TEST_DIR}/main.key"
BACKUP_KEY="${TEST_DIR}/backup.key"
WRONG_KEY="${TEST_DIR}/wrong.key"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "cryptsetup e2fsprogs util-linux"
    if [ "$(id -u)" -ne 0 ]; then
        # cryptsetup open and mount need CAP_SYS_ADMIN; without it the case cannot
        # produce a verdict, and pretending the environment is "not ready" would
        # hide a runner misconfiguration.
        LOG_ERROR "this case must run as root; current uid=$(id -u)"
        exit 1
    fi
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${MNT}"
    dd if=/dev/zero of="${IMG}" bs=1M count=200 status=none
    printf '%s' "MainRuyi@123" >"${MAIN_KEY}"
    printf '%s' "BackupRuyi@456" >"${BACKUP_KEY}"
    printf '%s' "WrongRuyi@789" >"${WRONG_KEY}"
    chmod 600 "${MAIN_KEY}" "${BACKUP_KEY}" "${WRONG_KEY}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: the image is plain data before formatting. Its size is the
    # script's own dd output, so it is logged rather than asserted; what matters is
    # that the image is not already a LUKS container.
    LOG_INFO "luks.img size=$(stat -c '%s' "${IMG}")"
    cryptsetup isLuks "${IMG}" >"${TEST_DIR}/isluks-before.log" 2>&1
    isluks_before_rc=$?
    test "${isluks_before_rc}" -ne 0
    CHECK_RESULT $? 0 0 "the test image is already a LUKS container before luksFormat: $(cat "${TEST_DIR}/isluks-before.log")"

    # Expected result 2: LUKS2 with aes-xts, a 512-bit key and sha256. The parameters
    # are requested explicitly so the verdict is about cryptsetup honouring them,
    # not about the distro's current defaults.
    cryptsetup luksFormat --batch-mode --type luks2 --cipher aes-xts-plain64 \
        --key-size 512 --hash sha256 --key-file "${MAIN_KEY}" "${IMG}" >"${TEST_DIR}/format.log" 2>&1
    format_rc=$?
    luks_dump=$(cryptsetup luksDump "${IMG}" 2>&1)
    dump_rc=$?
    test "${format_rc}" -eq 0 && test "${dump_rc}" -eq 0 &&
        printf '%s\n' "${luks_dump}" | grep -q "Version:[[:space:]]*2" &&
        printf '%s\n' "${luks_dump}" | grep -qi "cipher:[[:space:]]*aes-xts" &&
        printf '%s\n' "${luks_dump}" | grep -E "Key:" | grep -q "512 bits" &&
        printf '%s\n' "${luks_dump}" | grep -qi "Hash:[[:space:]]*sha256"
    CHECK_RESULT $? 0 0 "luksFormat header mismatch: rc=${format_rc} dump_rc=${dump_rc}: $(printf '%s\n' "${luks_dump}" | head -n 15)"

    # Expected result 3: open, ext4 creation and mount all succeed.
    cryptsetup open --key-file "${MAIN_KEY}" "${IMG}" luks-test >"${TEST_DIR}/open.log" 2>&1
    open_rc=$?
    mkfs.ext4 -q -F "${MAPPER}" >"${TEST_DIR}/mkfs.log" 2>&1
    mkfs_rc=$?
    mount -t ext4 "${MAPPER}" "${MNT}"
    mount_rc=$?
    test "${open_rc}" -eq 0 && test -b "${MAPPER}" && test "${mkfs_rc}" -eq 0 && test "${mount_rc}" -eq 0
    CHECK_RESULT $? 0 0 "LUKS open/mkfs/mount failed: open=${open_rc} mkfs=${mkfs_rc} mount=${mount_rc}: $(cat "${TEST_DIR}/open.log")"

    # Expected result 4: data is written with an md5, then unmount and close succeed.
    echo "luks-data" >"${MNT}/file.txt"
    md5_before=$(md5sum "${MNT}/file.txt" | awk '{print $1}')
    umount "${MNT}"
    umount_rc=$?
    cryptsetup close luks-test
    close_rc=$?
    test -n "${md5_before}" && test "${umount_rc}" -eq 0 && test "${close_rc}" -eq 0 && test ! -e "${MAPPER}"
    CHECK_RESULT $? 0 0 "data/unmount/close mismatch: md5='${md5_before}' umount=${umount_rc} close=${close_rc}"

    # Expected result 5: the wrong key is rejected and creates no mapping.
    cryptsetup open --key-file "${WRONG_KEY}" "${IMG}" luks-test >"${TEST_DIR}/wrong.log" 2>&1
    wrong_rc=$?
    dmsetup ls >"${TEST_DIR}/dm.log" 2>&1
    test "${wrong_rc}" -ne 0 && grep -qiE "no key available|not a valid|No usable key" "${TEST_DIR}/wrong.log" &&
        ! grep -q "luks-test" "${TEST_DIR}/dm.log"
    CHECK_RESULT $? 0 0 "wrong passphrase was not rejected, rc=${wrong_rc}: $(cat "${TEST_DIR}/wrong.log")"

    # Expected result 6.1: a second keyslot is added.
    cryptsetup luksAddKey --key-file "${MAIN_KEY}" "${IMG}" "${BACKUP_KEY}" >"${TEST_DIR}/addkey.log" 2>&1
    CHECK_RESULT $? 0 0 "luksAddKey failed: $(cat "${TEST_DIR}/addkey.log")"

    # Expected result 6.2: two keyslots exist.
    slots=$(cryptsetup luksDump "${IMG}" 2>/dev/null | grep -cE '^[[:space:]]+[0-9]+: luks2')
    test "${slots}" -eq 2
    CHECK_RESULT $? 0 0 "keyslot count is ${slots}, expected 2"

    # Expected result 6.3: both keys pass --test-passphrase.
    cryptsetup open --test-passphrase --key-file "${MAIN_KEY}" "${IMG}" >"${TEST_DIR}/test-main.log" 2>&1
    main_key_rc=$?
    cryptsetup open --test-passphrase --key-file "${BACKUP_KEY}" "${IMG}" >"${TEST_DIR}/test-backup.log" 2>&1
    backup_key_rc=$?
    test "${main_key_rc}" -eq 0 && test "${backup_key_rc}" -eq 0
    CHECK_RESULT $? 0 0 "test-passphrase failed: main=${main_key_rc} backup=${backup_key_rc}"

    # Expected result 6.4: the backup key unlocks and mounts the volume.
    cryptsetup open --key-file "${BACKUP_KEY}" "${IMG}" luks-test >"${TEST_DIR}/open-backup.log" 2>&1
    backup_open_rc=$?
    mount -t ext4 "${MAPPER}" "${MNT}"
    backup_mount_rc=$?
    test "${backup_open_rc}" -eq 0 && test "${backup_mount_rc}" -eq 0
    CHECK_RESULT $? 0 0 "backup key unlock/mount failed: open=${backup_open_rc} mount=${backup_mount_rc}: $(cat "${TEST_DIR}/open-backup.log")"

    # Expected result 6.5: the md5 still matches the earlier value.
    md5_after=$(md5sum "${MNT}/file.txt" | awk '{print $1}')
    test "${md5_after}" = "${md5_before}"
    CHECK_RESULT $? 0 0 "md5 changed after backup-key unlock: ${md5_after}/${md5_before}"

    # Expected result 7: no mapping remains and the image/mount point are deleted.
    umount "${MNT}"
    cryptsetup close luks-test
    dmsetup ls >"${TEST_DIR}/dm-final.log" 2>&1
    ! grep -q "luks-test" "${TEST_DIR}/dm-final.log"
    mapping_rc=$?
    rm -f "${IMG}"
    rmdir "${MNT}"
    test "${mapping_rc}" -eq 0 && test ! -e "${IMG}" && test ! -e "${MNT}"
    CHECK_RESULT $? 0 0 "cleanup mismatch: mapping_rc=${mapping_rc} image=$(test -e "${IMG}" && echo yes || echo no) mnt=$(test -e "${MNT}" && echo yes || echo no)"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if mountpoint -q "${MNT}" 2>/dev/null; then
        umount -l "${MNT}" >/dev/null 2>&1
    fi
    if [ -e "${MAPPER}" ]; then
        cryptsetup close luks-test >/dev/null 2>&1
    fi
    rm -f "${IMG}"
    rmdir "${MNT}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}" "${MNT}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
