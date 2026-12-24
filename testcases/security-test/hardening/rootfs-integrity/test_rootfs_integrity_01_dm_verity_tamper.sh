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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: self-built dm-verity catches a single-byte change and passes again after restore
# @TC        :   TC-SEC-RI-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=600
TEST_DIR="/tmp/sec_rootfs_integrity_01_dm_verity"
DATA="${TEST_DIR}/data.img"
HASH="${TEST_DIR}/hash.img"
TAMPER_OFFSET=8192

# 判据（三段式，本用例同时是"断言必须能失败"的自证）：
#   A `veritysetup format` 产出 root hash，`veritysetup verify` 对未改动的数据必须通过；
#   B 把数据文件**单个字节**改成别的值后，同一 root hash 的 verify 必须失败
#     （rc≠0 或输出含 verification failed）；
#   C 把该字节改回原值后 verify 必须重新通过 —— 证明 B 的失败来自那一个字节，
#     不是校验器坏了或格式本身不成立。
# A B C 全部成立才通过。镜像文件都在 ${TEST_DIR}，post_test 整目录删除；
# 全程不用循环设备、不碰真实块设备（veritysetup 可直接对普通文件做 format/verify）。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 才能做 veritysetup format (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    # openRuyi 上 `veritysetup` 是**独立包**（filelists 命中 package veritysetup），
    # `cryptsetup` 不含该二进制；少了它整例只能判红，所以必须显式列出。
    install_rc=0
    (DNF_INSTALL "cryptsetup veritysetup util-linux") || install_rc=$?
    # 工具 -> 提供它的包。缺哪个按这张表补装哪个，装完逐个 command -v 复核。
    local -A tool_pkg=(
        [veritysetup]=veritysetup
        [mkfs.ext4]=e2fsprogs
        [truncate]=util-linux
        [dd]=coreutils
        [od]=coreutils
        [cmp]=diffutils
    )
    local tool pkg missing="" missing_pkgs=""
    for tool in veritysetup mkfs.ext4 truncate dd cmp od; do
        command -v "${tool}" >/dev/null 2>&1 && continue
        pkg=${tool_pkg[${tool}]}
        install_one_rc=0
        (DNF_INSTALL "${pkg}") || install_one_rc=$?
        LOG_WARN "缺 ${tool}, 补装 ${pkg} (DNF_INSTALL rc=${install_one_rc})"
        if ! command -v "${tool}" >/dev/null 2>&1; then
            missing="${missing} ${tool}"
            missing_pkgs="${missing_pkgs} ${pkg}"
        fi
    done
    if [ -n "${missing}" ]; then
        avail=""
        for pkg in ${missing_pkgs}; do
            avail="${avail} dnf list --available ${pkg}: $(timeout 60 dnf list --available "${pkg}" 2>&1 | tr '\n' '|')"
        done
        LOG_ERROR "前置校验失败: 复核后仍缺${missing} (首次 DNF_INSTALL \"cryptsetup veritysetup util-linux\" rc=${install_rc}); 期望包:${missing_pkgs};${avail}"
        exit 1
    fi
    LOG_INFO "工具就绪: $(for tool in veritysetup mkfs.ext4 truncate dd cmp od; do printf '%s=%s ' "${tool}" "$(command -v "${tool}")"; done)"
    LOG_INFO "veritysetup: $(timeout 20 veritysetup --version 2>&1 | head -n 1)"
    LOG_INFO "End to prepare the test environment."
}

# 用同一 root hash 校验数据文件；输出 rc 到 stdout，便于逐段比对。
function verity_verify() {
    timeout 300 veritysetup verify "${DATA}" "${HASH}" "$1" >"${TEST_DIR}/verify.out" 2>&1
    printf '%s' "$?"
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 60 truncate -s 128M "${DATA}" 2>"${TEST_DIR}/truncate.err"
    truncate_rc=$?
    if [ "${truncate_rc}" -ne 0 ] || [ ! -s "${DATA}" ]; then
        LOG_ERROR "前置校验失败: 造 128M 镜像失败 (期望 truncate rc=0 且文件非空, 实测 rc=${truncate_rc} size=$(timeout 10 stat -c '%s' "${DATA}" 2>&1)); stderr: $(tr '\n' '|' <"${TEST_DIR}/truncate.err" | head -c 300)"
        exit 1
    fi

    timeout 300 mkfs.ext4 -q -F "${DATA}" >"${TEST_DIR}/mkfs.log" 2>&1
    mkfs_rc=$?
    if [ "${mkfs_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: mkfs.ext4 未成功 (期望 rc=0, 实测 rc=${mkfs_rc}): $(tr '\n' '|' <"${TEST_DIR}/mkfs.log" | head -c 600)"
        exit 1
    fi

    timeout 300 veritysetup format "${DATA}" "${HASH}" >"${TEST_DIR}/format.out" 2>&1
    format_rc=$?
    root_hash=$(timeout 10 sed -n 's/^[[:space:]]*Root hash:[[:space:]]*\([0-9a-fA-F]\{64\}\)[[:space:]]*$/\1/p' "${TEST_DIR}/format.out" | head -n 1)
    hash_size=$(timeout 10 stat -c '%s' "${HASH}" 2>/dev/null)
    LOG_INFO "veritysetup format rc=${format_rc} root_hash='${root_hash}' hash_device_size='${hash_size}'"
    if [ "${format_rc}" -ne 0 ] || [ -z "${root_hash}" ]; then
        LOG_ERROR "前置校验失败: veritysetup format 未产出 root hash (期望 rc=0 且输出 Root hash: <64 hex>, 实测 rc=${format_rc} '${root_hash}'); 输出: $(tr '\n' '|' <"${TEST_DIR}/format.out" | head -c 800); 内核 dm-verity: $(timeout 10 grep -c 'device-mapper' /proc/devices 2>/dev/null) 处"
        exit 1
    fi
    LOG_INFO "format 输出尾部: $(tail -n 6 "${TEST_DIR}/format.out" | tr '\n' '|' | head -c 500)"

    base_rc=$(verity_verify "${root_hash}")
    LOG_INFO "A 未改动 verify rc=${base_rc}: $(tr '\n' '|' <"${TEST_DIR}/verify.out" | head -c 400)"

    orig_byte=$(timeout 20 dd if="${DATA}" bs=1 skip="${TAMPER_OFFSET}" count=1 2>/dev/null | od -An -tu1 | tr -d ' \n')
    if [ -z "${orig_byte}" ]; then
        LOG_ERROR "前置校验失败: 读不出 offset=${TAMPER_OFFSET} 的字节 (期望 dd|od 得到 0-255, 实测 '${orig_byte}')"
        exit 1
    fi
    new_byte=$(((orig_byte + 1) % 256))
    printf "\\$(printf '%03o' "${new_byte}")" | timeout 20 dd of="${DATA}" bs=1 seek="${TAMPER_OFFSET}" count=1 conv=notrunc 2>/dev/null
    after_byte=$(timeout 20 dd if="${DATA}" bs=1 skip="${TAMPER_OFFSET}" count=1 2>/dev/null | od -An -tu1 | tr -d ' \n')
    if [ "${after_byte}" = "${orig_byte}" ]; then
        LOG_ERROR "前置校验失败: 篡改未落盘 (offset=${TAMPER_OFFSET} 仍为 ${orig_byte})"
        exit 1
    fi
    LOG_INFO "篡改: offset=${TAMPER_OFFSET} ${orig_byte} -> ${new_byte}"

    tamper_rc=$(verity_verify "${root_hash}")
    tamper_out=$(tr '\n' '|' <"${TEST_DIR}/verify.out" | head -c 500)
    LOG_INFO "B 篡改后 verify rc=${tamper_rc}: ${tamper_out}"

    # 恢复原字节，再校验一次（C 段）。
    printf "\\$(printf '%03o' "${orig_byte}")" | timeout 20 dd of="${DATA}" bs=1 seek="${TAMPER_OFFSET}" count=1 conv=notrunc 2>/dev/null
    restored_byte=$(timeout 20 dd if="${DATA}" bs=1 skip="${TAMPER_OFFSET}" count=1 2>/dev/null | od -An -tu1 | tr -d ' \n')
    restore_rc=$(verity_verify "${root_hash}")
    LOG_INFO "C 恢复字节(${restored_byte})后 verify rc=${restore_rc}: $(tr '\n' '|' <"${TEST_DIR}/verify.out" | head -c 400)"

    if [ "${base_rc}" -ne 0 ]; then
        LOG_ERROR "A 段失败: 未改动数据 verify rc=${base_rc} (期望 0); 输出: $(head -n 10 "${TEST_DIR}/verify.out" | tr '\n' '|' | head -c 500)"
    fi
    if [ "${tamper_rc}" -eq 0 ]; then
        LOG_ERROR "B 段失败: 单字节篡改后 verify 仍通过 (rc=0, 期望失败); offset=${TAMPER_OFFSET} ${orig_byte}->${new_byte}; 输出: ${tamper_out}"
    fi
    if [ "${restore_rc}" -ne 0 ]; then
        LOG_ERROR "C 段失败: 字节改回 ${restored_byte} 后 verify rc=${restore_rc} (期望 0), 说明 B 段的失败无法归因于那一个字节"
    fi

    [ "${base_rc}" -eq 0 ] && [ "${tamper_rc}" -ne 0 ] && [ "${restore_rc}" -eq 0 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=自建 dm-verity 卷 (${DATA} 128M) expected 未改 verify=0, 单字节篡改 verify!=0, 恢复后 verify=0 actual base=${base_rc} tamper=${tamper_rc} restore=${restore_rc} 篡改=${orig_byte}->${new_byte}@${TAMPER_OFFSET}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
