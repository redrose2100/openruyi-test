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
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   Security test: LUKS2 volume full lifecycle on a loop-backed file image
# @TC        :   TC-SEC-DP-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# LUKS 格式化在 riscv64（尤其 qemu 模拟）上很慢，给 600 秒。
EXECUTE_T=600
TEST_DIR="/tmp/security_dataprotect_01_luks"
IMG="${TEST_DIR}/luks.img"
KEY="${TEST_DIR}/luks.key"
MNT="${TEST_DIR}/mnt"
MAPPER="oe_sec_dp_luks"
PAYLOAD="openRuyi luks payload 2026-12-22"
LOOP=""

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # 上一次异常中断可能留下挂载/映射/loop，先清掉再做，避免 img 被占用。
    umount "${MNT}" >/dev/null 2>&1
    cryptsetup close "${MAPPER}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${MNT}"

    install_rc=0
    (DNF_INSTALL "cryptsetup e2fsprogs util-linux") || install_rc=$?
    if [ "${install_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: DNF_INSTALL \"cryptsetup e2fsprogs util-linux\" 未成功 (期望 rc=0, 实测 rc=${install_rc}); 缺任一包都无法做 LUKS 生命周期"
        exit 1
    fi

    local tool missing=""
    for tool in cryptsetup losetup mkfs.ext4 mount umount; do
        command -v "${tool}" >/dev/null 2>&1 || { missing="${tool}"; break; }
    done
    if [ -n "${missing}" ]; then
        LOG_ERROR "前置校验失败: ${missing} 缺失 (期望 cryptsetup util-linux e2fsprogs 提供, 实测 command -v ${missing} 为空)"
        exit 1
    fi

    # 稀疏 64M 镜像：不依赖额外磁盘，也不真占 64M。
    truncate -s 64M "${IMG}"
    truncate_rc=$?
    if [ "${truncate_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 创建 64M 镜像文件失败 (期望 truncate -s 64M 成功, 实测 rc=${truncate_rc})"
        exit 1
    fi
    printf '%s' "RuyiLukS@2026" >"${KEY}"
    chmod 600 "${KEY}"
    LOG_INFO "镜像 $(stat -c '%s' "${IMG}") 字节 (稀疏), 密钥文件 ${KEY}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    LOOP=$(losetup --show -f "${IMG}" 2>"${TEST_DIR}/losetup.err")
    losetup_rc=$?
    test "${losetup_rc}" -eq 0 && [ -n "${LOOP}" ] && test -b "${LOOP}"
    CHECK_RESULT $? 0 0 "losetup 应成功并返回块设备 (期望 rc=0 且设备存在, 实测 rc=${losetup_rc} device='${LOOP}'), stderr='$(tr '\n' ' ' <"${TEST_DIR}/losetup.err" | head -c 300)'"
    LOG_INFO "loop device: ${LOOP}"

    cryptsetup luksFormat --type luks2 --batch-mode --key-file "${KEY}" "${LOOP}" >"${TEST_DIR}/format.log" 2>&1
    format_rc=$?
    CHECK_RESULT "${format_rc}" 0 0 "cryptsetup luksFormat 期望 rc=0, 实测 rc=${format_rc}: $(tr '\n' ' ' <"${TEST_DIR}/format.log" | head -c 600)"

    cryptsetup luksDump "${LOOP}" >"${TEST_DIR}/dump.log" 2>&1
    dump_rc=$?
    cipher=$(sed -n 's/^[[:space:]]*Cipher:[[:space:]]*\(.*\)$/\1/p' "${TEST_DIR}/dump.log" | head -n 1)
    LOG_INFO "luksDump rc=${dump_rc} cipher='${cipher}'"
    test "${dump_rc}" -eq 0 && [ -n "${cipher}" ]
    CHECK_RESULT $? 0 0 "luksDump 期望成功且含 Cipher (期望 rc=0 且 Cipher 非空, 实测 rc=${dump_rc} cipher='${cipher}')"

    cryptsetup luksOpen --key-file "${KEY}" "${LOOP}" "${MAPPER}" >"${TEST_DIR}/open.log" 2>&1
    open_rc=$?
    test "${open_rc}" -eq 0 && test -b "/dev/mapper/${MAPPER}"
    CHECK_RESULT $? 0 0 "luksOpen 期望成功并出现 /dev/mapper/${MAPPER} (期望 rc=0, 实测 rc=${open_rc}): $(tr '\n' ' ' <"${TEST_DIR}/open.log" | head -c 600)"

    mkfs.ext4 -q -F "/dev/mapper/${MAPPER}" >"${TEST_DIR}/mkfs.log" 2>&1
    mkfs_rc=$?
    CHECK_RESULT "${mkfs_rc}" 0 0 "mkfs.ext4 期望 rc=0, 实测 rc=${mkfs_rc}: $(tr '\n' ' ' <"${TEST_DIR}/mkfs.log" | head -c 600)"

    mount "/dev/mapper/${MAPPER}" "${MNT}" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    test "${mount_rc}" -eq 0 && mountpoint -q "${MNT}"
    CHECK_RESULT $? 0 0 "mount 期望成功且挂载点生效 (期望 rc=0, 实测 rc=${mount_rc}): $(tr '\n' ' ' <"${TEST_DIR}/mount.log" | head -c 600)"

    printf '%s\n' "${PAYLOAD}" >"${MNT}/payload.txt"
    write_rc=$?
    test "${write_rc}" -eq 0 && test -s "${MNT}/payload.txt"
    CHECK_RESULT $? 0 0 "写入明文文件期望成功 (期望 rc=0, 实测 rc=${write_rc})"
    cp -f "${MNT}/payload.txt" "${TEST_DIR}/payload.ref"
    md5_before=$(md5sum "${MNT}/payload.txt" | awk '{print $1}')
    test -n "${md5_before}"
    CHECK_RESULT $? 0 0 "卷内文件 md5 期望非空, 实测 '${md5_before}'"
    LOG_INFO "写入完成 md5=${md5_before}"

    umount "${MNT}" >"${TEST_DIR}/umount.log" 2>&1
    umount_rc=$?
    test "${umount_rc}" -eq 0 && ! mountpoint -q "${MNT}"
    CHECK_RESULT $? 0 0 "umount 期望成功且挂载点已卸载 (期望 rc=0, 实测 rc=${umount_rc}): $(tr '\n' ' ' <"${TEST_DIR}/umount.log" | head -c 600)"

    cryptsetup close "${MAPPER}" >"${TEST_DIR}/close.log" 2>&1
    close_rc=$?
    test "${close_rc}" -eq 0 && [ ! -e "/dev/mapper/${MAPPER}" ]
    CHECK_RESULT $? 0 0 "luksClose 期望成功且映射消失 (期望 rc=0, 实测 rc=${close_rc}): $(tr '\n' ' ' <"${TEST_DIR}/close.log" | head -c 600)"

    # 复用验证：同一 LUKS 卷重新打开后内容必须一致，证明加密卷可正常反复使用。
    cryptsetup luksOpen --key-file "${KEY}" "${LOOP}" "${MAPPER}" >"${TEST_DIR}/reopen.log" 2>&1
    reopen_rc=$?
    test "${reopen_rc}" -eq 0 && test -b "/dev/mapper/${MAPPER}"
    CHECK_RESULT $? 0 0 "重新 luksOpen 期望成功 (期望 rc=0, 实测 rc=${reopen_rc}): $(tr '\n' ' ' <"${TEST_DIR}/reopen.log" | head -c 600)"

    mount "/dev/mapper/${MAPPER}" "${MNT}" >"${TEST_DIR}/remount.log" 2>&1
    remount_rc=$?
    test "${remount_rc}" -eq 0 && mountpoint -q "${MNT}"
    CHECK_RESULT $? 0 0 "重新 mount 期望成功 (期望 rc=0, 实测 rc=${remount_rc}): $(tr '\n' ' ' <"${TEST_DIR}/remount.log" | head -c 600)"

    md5_after=$(md5sum "${MNT}/payload.txt" 2>/dev/null | awk '{print $1}')
    cmp -s "${MNT}/payload.txt" "${TEST_DIR}/payload.ref"
    cmp_rc=$?
    test -n "${md5_after}" && [ "${md5_after}" = "${md5_before}" ] && [ "${cmp_rc}" -eq 0 ]
    CHECK_RESULT $? 0 0 "重开后内容期望一致 (期望 md5='${md5_before}' 且 cmp rc=0, 实测 md5='${md5_after}' cmp rc=${cmp_rc})"

    LOG_INFO "LUKS 生命周期完成: 格式化/打开/挂载/写入/关闭/重开/校验 全通, cipher='${cipher}'"
    LOG_INFO "End to run test."
}

# 清理必须逐级做完：任何一步失败都继续做剩下的，否则残留 loop 设备会污染后续用例。
# 每一步的失败都要落日志，不能静默 || true。
function post_test() {
    LOG_INFO "Start to restore the test environment."
    if mountpoint -q "${MNT}" 2>/dev/null; then
        umount "${MNT}" || LOG_WARN "post_test: umount ${MNT} 失败 (残留挂载, 需人工处理)"
    fi
    if [ -e "/dev/mapper/${MAPPER}" ]; then
        cryptsetup close "${MAPPER}" || LOG_WARN "post_test: cryptsetup close ${MAPPER} 失败 (残留映射, 需人工处理)"
    fi
    if [ -n "${LOOP}" ] && [ -b "${LOOP}" ]; then
        losetup -d "${LOOP}" || LOG_WARN "post_test: losetup -d ${LOOP} 失败 (残留 loop, 需人工处理)"
    else
        # 变量丢失（例如用例中途异常）时按镜像反查，避免只靠变量漏清理。
        for dev in $(losetup -j "${IMG}" 2>/dev/null | cut -d: -f1); do
            losetup -d "${dev}" || LOG_WARN "post_test: losetup -d ${dev} 失败 (残留 loop, 需人工处理)"
        done
    fi
    rm -f "${IMG}" "${KEY}"
    rmdir "${MNT}" 2>/dev/null
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
