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
# @Desc      :   corrupted input, permission denial and no-space handling
# @TC        :   TC-TR-0015-04
# @Upstream  :   testcases/functional/pkgs/TC-TR-0015-04.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_pkgs_errors"
TINY_MNT="/mnt/ruyi-tiny"
TEST_USER="openruyi"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "tar gzip xz zstd coreutils"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/src" "${TEST_DIR}/dest-truncated" "${TEST_DIR}/dest-perm" \
        "${TEST_DIR}/dest-tiny" "${TEST_DIR}/comp"
    echo "I am a bystander" >"${TEST_DIR}/bystander.txt"
    md5sum "${TEST_DIR}/bystander.txt" | awk '{print $1}' >"${TEST_DIR}/bystander.md5"
    echo "a-data" >"${TEST_DIR}/src/a.txt"
    (cd "${TEST_DIR}/src" && tar -cf "${TEST_DIR}/complete.tar" a.txt)
    head -c 512 "${TEST_DIR}/complete.tar" >"${TEST_DIR}/truncated.tar"
    head -c 8388608 /dev/urandom >"${TEST_DIR}/big.bin"
    tar -cf "${TEST_DIR}/big.tar" -C "${TEST_DIR}" big.bin
    if ! id -u "${TEST_USER}" >/dev/null 2>&1 || ! command -v runuser >/dev/null 2>&1; then
        LOG_WARN "skip: user ${TEST_USER} or runuser is unavailable for the permission scenario"
        exit 255
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: the truncated archive fails with EOF and is not recoverable.
    tar -xf "${TEST_DIR}/truncated.tar" -C "${TEST_DIR}/dest-truncated" >"${TEST_DIR}/truncated.log" 2>&1
    truncated_rc=$?
    bystander_now=$(md5sum "${TEST_DIR}/bystander.txt" | awk '{print $1}')
    bystander_before=$(cat "${TEST_DIR}/bystander.md5")
    test "${truncated_rc}" -ne 0 &&
        grep -q "Unexpected EOF in archive" "${TEST_DIR}/truncated.log" &&
        grep -q "Error is not recoverable" "${TEST_DIR}/truncated.log" &&
        test "${bystander_now}" = "${bystander_before}"
    CHECK_RESULT $? 0 0 "truncated tar handling mismatch, rc=${truncated_rc}: $(tail -n 5 "${TEST_DIR}/truncated.log")"

    # Expected result 2: extraction into a 555 directory is denied for a normal user.
    chmod 555 "${TEST_DIR}/dest-perm"
    runuser -u "${TEST_USER}" -- tar -xf "${TEST_DIR}/complete.tar" -C "${TEST_DIR}/dest-perm" \
        >"${TEST_DIR}/perm.log" 2>&1
    perm_rc=$?
    test "${perm_rc}" -ne 0 && grep -q "Cannot open: Permission denied" "${TEST_DIR}/perm.log"
    CHECK_RESULT $? 0 0 "permission-denied extraction mismatch, rc=${perm_rc}: $(cat "${TEST_DIR}/perm.log")"

    # Expected result 3: extracting an 8MB file into a 1M tmpfs fails and fills it.
    mkdir -p "${TINY_MNT}"
    mount -t tmpfs -o size=1M tmpfs "${TINY_MNT}"
    mount_rc=$?
    test "${mount_rc}" -eq 0 || {
        LOG_ERROR "failed to mount the 1M tmpfs, rc=${mount_rc}"
        exit 1
    }
    tar -xf "${TEST_DIR}/big.tar" -C "${TINY_MNT}" >"${TEST_DIR}/tiny.log" 2>&1
    tiny_rc=$?
    used_pct=$(df -h "${TINY_MNT}" | awk 'NR==2 {print $5}')
    test "${tiny_rc}" -ne 0 && grep -q "Wrote only" "${TEST_DIR}/tiny.log" &&
        grep -q "Exiting with failure status" "${TEST_DIR}/tiny.log" && test "${used_pct}" = "100%"
    CHECK_RESULT $? 0 0 "tmpfs no-space handling mismatch, rc=${tiny_rc} used=${used_pct}: $(tail -n 5 "${TEST_DIR}/tiny.log")"

    # Expected result 4: all three truncated packages fail both test and decompression.
    (cd "${TEST_DIR}/comp" && gzip -k "${TEST_DIR}/big.bin" && xz -k "${TEST_DIR}/big.bin" && zstd -k "${TEST_DIR}/big.bin") \
        >"${TEST_DIR}/compress.log" 2>&1
    gz=${TEST_DIR}/comp/big.bin.gz
    xz=${TEST_DIR}/comp/big.bin.xz
    zst=${TEST_DIR}/comp/big.bin.zst
    head -c $(( $(stat -c '%s' "${gz}") / 2 )) "${gz}" >"${TEST_DIR}/half.gz"
    head -c $(( $(stat -c '%s' "${xz}") / 2 )) "${xz}" >"${TEST_DIR}/half.xz"
    head -c $(( $(stat -c '%s' "${zst}") / 2 )) "${zst}" >"${TEST_DIR}/half.zst"
    gzip -t "${TEST_DIR}/half.gz" >"${TEST_DIR}/gz-t.log" 2>&1; gz_t_rc=$?
    xz -t "${TEST_DIR}/half.xz" >"${TEST_DIR}/xz-t.log" 2>&1; xz_t_rc=$?
    zstd -t "${TEST_DIR}/half.zst" >"${TEST_DIR}/zst-t.log" 2>&1; zst_t_rc=$?
    gzip -dc "${TEST_DIR}/half.gz" >/dev/null 2>"${TEST_DIR}/gz-d.log"; gz_d_rc=$?
    xz -dc "${TEST_DIR}/half.xz" >/dev/null 2>"${TEST_DIR}/xz-d.log"; xz_d_rc=$?
    zstd -dc "${TEST_DIR}/half.zst" >/dev/null 2>"${TEST_DIR}/zst-d.log"; zst_d_rc=$?
    test "${gz_t_rc}" -eq 1 && test "${xz_t_rc}" -eq 1 && test "${zst_t_rc}" -eq 1 &&
        test "${gz_d_rc}" -eq 1 && test "${xz_d_rc}" -eq 1 && test "${zst_d_rc}" -eq 1 &&
        grep -qi "unexpected end of file" "${TEST_DIR}/gz-t.log" &&
        grep -q "Unexpected end of input" "${TEST_DIR}/xz-t.log" &&
        grep -q "premature end" "${TEST_DIR}/zst-t.log"
    CHECK_RESULT $? 0 0 "truncated compression handling mismatch: gz=${gz_t_rc}/${gz_d_rc} xz=${xz_t_rc}/${xz_d_rc} zst=${zst_t_rc}/${zst_d_rc}"

    # Expected result 5: the bystander file is untouched.
    bystander_now=$(md5sum "${TEST_DIR}/bystander.txt" | awk '{print $1}')
    bystander_before=$(cat "${TEST_DIR}/bystander.md5")
    bystander_content=$(cat "${TEST_DIR}/bystander.txt")
    a_size=$(stat -c '%s' "${TEST_DIR}/dest-truncated/a.txt" 2>/dev/null)
    test "${bystander_now}" = "${bystander_before}" && test "${bystander_content}" = "I am a bystander" &&
        test -n "${a_size}"
    CHECK_RESULT $? 0 0 "bystander file was modified: md5=${bystander_now}/${bystander_before} content='${bystander_content}'"

    # Expected result 6: tmpfs is unmounted and the test directory is removed.
    umount "${TINY_MNT}"
    umount_rc=$?
    rmdir "${TINY_MNT}"
    rm -rf "${TEST_DIR}"
    test "${umount_rc}" -eq 0 && test ! -e "${TINY_MNT}" && test ! -e "${TEST_DIR}"
    CHECK_RESULT $? 0 0 "cleanup failed: umount=${umount_rc}, mnt_exists=$(test -e "${TINY_MNT}" && echo yes || echo no)"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if mountpoint -q "${TINY_MNT}" 2>/dev/null; then
        umount "${TINY_MNT}" >/dev/null 2>&1
    fi
    rmdir "${TINY_MNT}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
