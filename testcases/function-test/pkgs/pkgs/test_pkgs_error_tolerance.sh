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
    if ! id -u "${TEST_USER}" >/dev/null 2>&1; then
        # openruyi is the image's default user; its absence is a product defect.
        LOG_ERROR "the default user ${TEST_USER} is missing: the permission scenario cannot run"
        exit 1
    fi
    if ! command -v runuser >/dev/null 2>&1; then
        LOG_ERROR "runuser is not available to execute commands as ${TEST_USER}"
        exit 1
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
    LOG_INFO "truncated tar diagnostic: $(grep -miE 'unexpected eof|not recoverable' "${TEST_DIR}/truncated.log" | head -n 2 | tr '\n' '|')"
    # Verdict: tar failed and the bystander file was untouched. The exact wording is
    # diagnostic because GNU tar phrases the same failure differently across versions.
    test "${truncated_rc}" -ne 0 && test "${bystander_now}" = "${bystander_before}"
    CHECK_RESULT $? 0 0 "truncated tar handling mismatch, rc=${truncated_rc}: $(tail -n 5 "${TEST_DIR}/truncated.log")"

    # Expected result 2: extraction into a 555 directory is denied for a normal user.
    chmod 555 "${TEST_DIR}/dest-perm"
    runuser -u "${TEST_USER}" -- tar -xf "${TEST_DIR}/complete.tar" -C "${TEST_DIR}/dest-perm" \
        >"${TEST_DIR}/perm.log" 2>&1
    perm_rc=$?
    LOG_INFO "permission-denied diagnostic: $(grep -miE 'cannot open|permission denied' "${TEST_DIR}/perm.log" | head -n 1)"
    # Verdict: extraction failed and nothing was created in the protected directory.
    test "${perm_rc}" -ne 0 && test -z "$(ls -A "${TEST_DIR}/dest-perm" 2>/dev/null)"
    CHECK_RESULT $? 0 0 "permission-denied extraction mismatch, rc=${perm_rc}: $(cat "${TEST_DIR}/perm.log")"

    # Expected result 3: extracting an 8MB file into a 1M tmpfs fails and fills it.
    mkdir -p "${TINY_MNT}"
    mount -t tmpfs -o size=1M tmpfs "${TINY_MNT}"
    mount_rc=$?
    tiny_size=$(findmnt -n -o SIZE --target "${TINY_MNT}" 2>/dev/null)
    if [ "${mount_rc}" -ne 0 ] || [ -z "${tiny_size}" ]; then
        LOG_ERROR "failed to mount the 1M tmpfs, rc=${mount_rc}: $(findmnt -n "${TINY_MNT}" 2>&1)"
        exit 1
    fi
    LOG_INFO "tmpfs mounted at ${TINY_MNT}: ${tiny_size}"
    tar -xf "${TEST_DIR}/big.tar" -C "${TINY_MNT}" >"${TEST_DIR}/tiny.log" 2>&1
    tiny_rc=$?
    avail_bytes=$(df -B1 --output=avail "${TINY_MNT}" 2>/dev/null | tail -n 1 | tr -d ' ')
    LOG_INFO "tmpfs diagnostic: avail=${avail_bytes} $(grep -miE 'wrote only|failure status' "${TEST_DIR}/tiny.log" | head -n 2 | tr '\n' '|')"
    # Verdict: tar failed because the filesystem ran out of space (zero bytes left),
    # not because of tar's wording or df's rounded percentage.
    test "${tiny_rc}" -ne 0 && test -n "${avail_bytes}" && test "${avail_bytes}" -eq 0
    CHECK_RESULT $? 0 0 "tmpfs no-space handling mismatch, rc=${tiny_rc} avail=${avail_bytes}: $(tail -n 5 "${TEST_DIR}/tiny.log")"

    # Expected result 4: all three truncated packages fail both test and decompression.
    # -k 会把产物写在输入文件旁边（${TEST_DIR}/），不是 cwd 里；这里显式 -c 重定向到
    # comp/，避免取到不存在的路径后拿空值参与算术（那会变成 arithmetic syntax error）。
    mkdir -p "${TEST_DIR}/comp"
    gz=${TEST_DIR}/comp/big.bin.gz
    xz=${TEST_DIR}/comp/big.bin.xz
    zst=${TEST_DIR}/comp/big.bin.zst
    gzip -c "${TEST_DIR}/big.bin" >"${gz}" 2>"${TEST_DIR}/compress.log"
    gz_c_rc=$?
    xz -c "${TEST_DIR}/big.bin" >"${xz}" 2>>"${TEST_DIR}/compress.log"
    xz_c_rc=$?
    zstd -q -c "${TEST_DIR}/big.bin" >"${zst}" 2>>"${TEST_DIR}/compress.log"
    zst_c_rc=$?
    # 压缩产物拿不到就是压缩工具的问题（判红），不能让它退化成算术错误。
    compress_bad=""
    for one in "${gz}" "${xz}" "${zst}"; do
        if [ ! -s "${one}" ]; then
            compress_bad="${compress_bad} ${one}"
        fi
    done
    if [ -n "${compress_bad}" ]; then
        LOG_ERROR "compression produced no usable output (gz_rc=${gz_c_rc} xz_rc=${xz_c_rc} zst_rc=${zst_c_rc}) missing:${compress_bad}: $(tail -n 5 "${TEST_DIR}/compress.log")"
        exit 1
    fi
    gz_size=$(stat -c '%s' "${gz}")
    xz_size=$(stat -c '%s' "${xz}")
    zst_size=$(stat -c '%s' "${zst}")
    head -c $(( gz_size / 2 )) "${gz}" >"${TEST_DIR}/half.gz"
    head -c $(( xz_size / 2 )) "${xz}" >"${TEST_DIR}/half.xz"
    head -c $(( zst_size / 2 )) "${zst}" >"${TEST_DIR}/half.zst"
    gzip -t "${TEST_DIR}/half.gz" >"${TEST_DIR}/gz-t.log" 2>&1; gz_t_rc=$?
    xz -t "${TEST_DIR}/half.xz" >"${TEST_DIR}/xz-t.log" 2>&1; xz_t_rc=$?
    zstd -t "${TEST_DIR}/half.zst" >"${TEST_DIR}/zst-t.log" 2>&1; zst_t_rc=$?
    gzip -dc "${TEST_DIR}/half.gz" >/dev/null 2>"${TEST_DIR}/gz-d.log"; gz_d_rc=$?
    xz -dc "${TEST_DIR}/half.xz" >/dev/null 2>"${TEST_DIR}/xz-d.log"; xz_d_rc=$?
    zstd -dc "${TEST_DIR}/half.zst" >/dev/null 2>"${TEST_DIR}/zst-d.log"; zst_d_rc=$?
    LOG_INFO "truncated compression diagnostic: gz='$(head -n 1 "${TEST_DIR}/gz-t.log")' xz='$(head -n 1 "${TEST_DIR}/xz-t.log")' zst='$(head -n 1 "${TEST_DIR}/zst-t.log")'"
    # Verdict: every tool rejects the truncated stream on both -t and -dc. The exact
    # exit code and the message wording differ between gzip/xz/zstd versions, so only
    # "non-zero" plus "it is a truncation diagnostic" (recorded above) is required.
    test "${gz_t_rc}" -ne 0 && test "${xz_t_rc}" -ne 0 && test "${zst_t_rc}" -ne 0 &&
        test "${gz_d_rc}" -ne 0 && test "${xz_d_rc}" -ne 0 && test "${zst_d_rc}" -ne 0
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
    if mountpoint -q "${TINY_MNT}" 2>/dev/null; then
        LOG_ERROR "${TINY_MNT} is still mounted after cleanup"
        exit 1
    fi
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
