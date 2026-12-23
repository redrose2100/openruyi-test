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
# @Desc      :   matrix 文件系统套件的公共夹具：镜像、mkfs、挂载点、快照与回收。
#
# 用例只负责"本场景的一条可失败判定"，公共步骤走这里，保证 48 例的
# 创建/清理口径一致。工具缺失先按 tool -> package 预装（见 matrix_tools.sh），
# 装完仍缺、mkfs 失败才判红。loop 设备属于环境能力：modprobe loop 后仍拿不到
# 按约定 exit 255 + skip_reason=no-loop-device，并把 losetup/ls 原文带进证据。
# #############################################

source "${OET_PATH}/testcases/lib/restore.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/matrix_tools.sh"

MATRIX_TYPE=""
MATRIX_DEV=""
MATRIX_MNT=""
MATRIX_IMG=""
MATRIX_MKFS_LOG=""
MATRIX_MKFS_RC=""
MATRIX_SELECT_NOTE=""

# 可用的 mkfs 包装名：mkfs.vfat 对应用 -F 32，其余 -F/-f 由调用点给。
function matrix_mkfs_cmd() {
    printf 'mkfs.%s' "$1"
}


MATRIX_MODPROBE_RC=0
MATRIX_MODPROBE_OUT=""
MATRIX_TRY_REASON=""

function matrix_load_loop_module() {
    MATRIX_MODPROBE_OUT=$(modprobe loop 2>&1)
    MATRIX_MODPROBE_RC=$?
    LOG_INFO "modprobe loop rc=${MATRIX_MODPROBE_RC} output='${MATRIX_MODPROBE_OUT}'"
    return 0
}

# 环境无法构造 loop（模块/设备缺失）：按约定只允许 exit 255，并带三份原文。
function matrix_skip_no_loop() {
    local loops devices
    loops=$(losetup -a 2>&1 | tr '\n' '|')
    devices=$(ls -1 /dev/loop* 2>&1 | tr '\n' '|')
    LOG_ERROR "Environment cannot construct a loop device: modprobe loop rc=${MATRIX_MODPROBE_RC} output='${MATRIX_MODPROBE_OUT}'; losetup -a='${loops}'; ls /dev/loop*='${devices}'"
    fixture_skip no-loop-device "modprobe loop rc=${MATRIX_MODPROBE_RC} output='${MATRIX_MODPROBE_OUT}' losetup -a='${loops}' devices='${devices}'"
}

# 尝试为一个工具装包：0=已可用，1=包不在仓/装完仍缺（原因在 MATRIX_TRY_REASON）。
function matrix_try_install_tool() {
    local tool=$1 pkg
    MATRIX_TRY_REASON=""
    if command -v "${tool}" >/dev/null 2>&1; then
        return 0
    fi
    pkg=$(matrix_pkg_for_tool "${tool}")
    if [ -z "${pkg}" ]; then
        MATRIX_TRY_REASON="${tool}: no package mapping"
        return 1
    fi
    if rpm -q "${pkg}" >/dev/null 2>&1; then
        MATRIX_TRY_REASON="${tool}: ${pkg} installed but command still missing"
        return 1
    fi
    if ! _matrix_pkg_available "${pkg}"; then
        MATRIX_TRY_REASON="${tool}: ${pkg} not in repositories (dnf list --available rc=${MATRIX_LIST_RC} output='$(printf '%s' "${MATRIX_LIST_OUT}" | tr '\n' '|' | head -c 400)')"
        return 1
    fi
    matrix_install_package "${pkg}"
    if command -v "${tool}" >/dev/null 2>&1; then
        return 0
    fi
    MATRIX_TRY_REASON="${tool}: still missing after installing ${pkg}"
    return 1
}

# matrix_fs_prepare <fstype> <size> <tag> [mkfs-extra-args]
# 快照挂载表与 loop，建镜像并 mkfs；tmpfs 走内存挂载，不需要镜像。
function matrix_fs_prepare() {
    local type=$1 size=$2 tag=$3
    shift 3
    local extra=("$@")
    local tool log
    MATRIX_TYPE=${type}
    TEST_DIR=${TEST_DIR:-/tmp/ft_matrix_${tag}}
    MATRIX_MKFS_LOG="${TEST_DIR}/mkfs.log"
    MATRIX_MNT="${TEST_DIR}/mnt"
    rm -rf "${TEST_DIR}"
    mkdir -p "${MATRIX_MNT}"

    if ! snapshot_mounts; then
        LOG_ERROR "Precondition failed: cannot snapshot mount table"
        exit 1
    fi
    if ! snapshot_loops; then
        LOG_ERROR "Precondition failed: cannot snapshot loop devices"
        exit 1
    fi

    if [ "${type}" = "tmpfs" ]; then
        matrix_require_tools mount umount findmnt
        MATRIX_DEV="tmpfs"
        : >"${MATRIX_MKFS_LOG}"
        MATRIX_MKFS_RC=0
        return 0
    fi

    tool=$(matrix_mkfs_cmd "${type}")
    matrix_require_tools "${tool}" mount umount losetup findmnt truncate blkid mountpoint md5sum stat df dd sync wc
    matrix_load_loop_module
    tmp_disk "${size}" "${tag}" || {
        LOG_ERROR "Precondition failed: cannot create ${size} image for ${type}"
        exit 1
    }
    MATRIX_IMG=${TMP_DISK_PATH}
    if ! loop_dev "${MATRIX_IMG}"; then
        matrix_skip_no_loop
    fi
    MATRIX_DEV=${LOOP_DEV}
    "${tool}" "${extra[@]}" "${MATRIX_DEV}" >"${MATRIX_MKFS_LOG}" 2>&1
    MATRIX_MKFS_RC=$?
    if [ "${MATRIX_MKFS_RC}" -ne 0 ]; then
        log=$(tr '\n' '|' <"${MATRIX_MKFS_LOG}" | head -c 600)
        LOG_ERROR "Precondition failed: ${tool} ${MATRIX_DEV} rc=${MATRIX_MKFS_RC} output='${log}'"
        exit 1
    fi
    return 0
}

# matrix_pick_fs_prepare <size> <tag>：btrfs 优先，失败则回落到 vfat；
# 两个都失败时把两次 mkfs 原文一起打出来并判红。
function matrix_pick_fs_prepare() {
    local size=$1 tag=$2 tool log cand
    local tried=""
    TEST_DIR=${TEST_DIR:-/tmp/ft_matrix_${tag}}
    MATRIX_MKFS_LOG="${TEST_DIR}/mkfs.log"
    MATRIX_MNT="${TEST_DIR}/mnt"
    rm -rf "${TEST_DIR}"
    mkdir -p "${MATRIX_MNT}"
    if ! snapshot_mounts || ! snapshot_loops; then
        LOG_ERROR "Precondition failed: cannot snapshot mount table or loop devices"
        exit 1
    fi
    matrix_require_tools mount umount losetup findmnt truncate blkid mountpoint md5sum stat df dd sync wc
    matrix_load_loop_module
    tmp_disk "${size}" "${tag}" || {
        LOG_ERROR "Precondition failed: cannot create ${size} image"
        exit 1
    }
    MATRIX_IMG=${TMP_DISK_PATH}
    if ! loop_dev "${MATRIX_IMG}"; then
        matrix_skip_no_loop
    fi
    MATRIX_DEV=${LOOP_DEV}
    for cand in btrfs vfat; do
        tool=$(matrix_mkfs_cmd "${cand}")
        if ! command -v "${tool}" >/dev/null 2>&1; then
            if ! matrix_try_install_tool "${tool}"; then
                tried="${tried}${MATRIX_TRY_REASON}; "
                continue
            fi
        fi
        if [ "${cand}" = "vfat" ]; then
            "${tool}" -F 32 "${MATRIX_DEV}" >"${MATRIX_MKFS_LOG}" 2>&1
        else
            "${tool}" -f "${MATRIX_DEV}" >"${MATRIX_MKFS_LOG}" 2>&1
        fi
        MATRIX_MKFS_RC=$?
        if [ "${MATRIX_MKFS_RC}" -eq 0 ]; then
            MATRIX_TYPE=${cand}
            MATRIX_SELECT_NOTE="${tried}${tool}: ok"
            return 0
        fi
        log=$(tr '\n' '|' <"${MATRIX_MKFS_LOG}" | head -c 400)
        tried="${tried}${tool} rc=${MATRIX_MKFS_RC} output='${log}'; "
    done
    LOG_ERROR "Precondition failed: neither btrfs nor vfat could be created (${tried})"
    exit 1
}

# matrix_mount <opts>：挂到 MATRIX_MNT，结果码放 MATRIX_MOUNT_RC，输出放 MATRIX_MOUNT_LOG。
function matrix_mount() {
    MATRIX_MOUNT_LOG="${TEST_DIR}/mount.log"
    mount "$@" -t "${MATRIX_TYPE}" "${MATRIX_DEV}" "${MATRIX_MNT}" >"${MATRIX_MOUNT_LOG}" 2>&1
    MATRIX_MOUNT_RC=$?
    return "${MATRIX_MOUNT_RC}"
}

function matrix_umount() {
    umount "${MATRIX_MNT}" >"${TEST_DIR}/umount.log" 2>&1
    return $?
}

# matrix_evidence <file>：失败消息里用的原文摘要（单行、截断）。
function matrix_evidence() {
    local file=$1
    if [ ! -r "${file}" ]; then
        printf '<unreadable:%s>' "${file}"
        return 0
    fi
    tr '\n' '|' <"${file}" | head -c 400
}

function matrix_fs_cleanup() {
    if [ -n "${MATRIX_MNT}" ] && mountpoint -q "${MATRIX_MNT}" 2>/dev/null; then
        umount -f "${MATRIX_MNT}" >/dev/null 2>&1 || umount -l "${MATRIX_MNT}" >/dev/null 2>&1
    fi
    cleanup_fixture
    restore_loops
    restore_mounts
    rm -rf "${TEST_DIR}"
}

# 下述 primitives 只跑工具并记录 tool/rc/输出，期望值由用例自己写死。
MATRIX_TOOL=""
MATRIX_RC=0
MATRIX_LOG=""
MATRIX_DETAIL=""

function _matrix_record() {
    MATRIX_TOOL=$1
    MATRIX_RC=$2
    MATRIX_LOG=$3
    MATRIX_DETAIL=$(matrix_evidence "${MATRIX_LOG}")
    LOG_INFO "tool=${MATRIX_TOOL} rc=${MATRIX_RC} output='${MATRIX_DETAIL}'"
}

function matrix_fs_mount_now() {
    local opts=("$@")
    matrix_mount "${opts[@]}"
    _matrix_record "mount -t ${MATRIX_TYPE} ${opts[*]:-}" "${MATRIX_MOUNT_RC}" "${MATRIX_MOUNT_LOG}"
    return "${MATRIX_MOUNT_RC}"
}

# fsck：ext4=e2fsck -fn，xfs=xfs_repair -n，btrfs=btrfs check --readonly，
# vfat=fsck.fat -n，tmpfs 没有离线检查工具（tool 置空，rc=127）。
function matrix_fs_fsck() {
    local log="${TEST_DIR}/fsck.log"
    case "${MATRIX_TYPE}" in
    ext4)
        matrix_require_tools e2fsck
        e2fsck -fn "${MATRIX_DEV}" >"${log}" 2>&1
        _matrix_record "e2fsck -fn" $? "${log}"
        ;;
    xfs)
        matrix_require_tools xfs_repair
        xfs_repair -n "${MATRIX_DEV}" >"${log}" 2>&1
        _matrix_record "xfs_repair -n" $? "${log}"
        ;;
    btrfs)
        matrix_require_tools btrfs
        btrfs check --readonly "${MATRIX_DEV}" >"${log}" 2>&1
        _matrix_record "btrfs check --readonly" $? "${log}"
        ;;
    vfat)
        matrix_require_tools fsck.fat
        fsck.fat -n "${MATRIX_DEV}" >"${log}" 2>&1
        _matrix_record "fsck.fat -n" $? "${log}"
        ;;
    tmpfs)
        printf 'tmpfs has no offline fsck tool\n' >"${log}"
        _matrix_record "" 127 "${log}"
        ;;
    esac
    return 0
}

# 在线扩容：mounted 状态下执行，记录扩容前后的 1K 块数。
MATRIX_BEFORE=""
MATRIX_AFTER=""

function matrix_fs_online_resize() {
    local log="${TEST_DIR}/resize.log"
    MATRIX_BEFORE=$(df -k --output=size "${MATRIX_MNT}" 2>/dev/null | tail -n 1 | tr -d ' ')
    case "${MATRIX_TYPE}" in
    ext4)
        matrix_require_tools resize2fs
        resize2fs "${MATRIX_DEV}" >"${log}" 2>&1
        _matrix_record "resize2fs mounted" $? "${log}"
        ;;
    xfs)
        matrix_require_tools xfs_growfs
        xfs_growfs "${MATRIX_MNT}" >"${log}" 2>&1
        _matrix_record "xfs_growfs" $? "${log}"
        ;;
    btrfs)
        matrix_require_tools btrfs
        btrfs filesystem resize max "${MATRIX_MNT}" >"${log}" 2>&1
        _matrix_record "btrfs filesystem resize max" $? "${log}"
        ;;
    vfat)
        printf 'vfat cannot be resized online by the distro tools\n' >"${log}"
        _matrix_record "" 127 "${log}"
        ;;
    tmpfs)
        matrix_require_tools mount
        mount -o remount,size=$((16 * 1024 * 1024)) "${MATRIX_MNT}" >"${log}" 2>&1
        _matrix_record "mount -o remount,size=16M tmpfs" $? "${log}"
        ;;
    esac
    MATRIX_AFTER=$(df -k --output=size "${MATRIX_MNT}" 2>/dev/null | tail -n 1 | tr -d ' ')
    LOG_INFO "online_resize df: before=${MATRIX_BEFORE:-<none>} after=${MATRIX_AFTER:-<none>} rc=${MATRIX_RC}"
    return 0
}

# 离线扩容：先卸载，扩容工具按 fs 选择；xfs/btrfs/vfat/tmpfs 无离线路径。
function matrix_fs_offline_resize() {
    local log="${TEST_DIR}/resize.log"
    matrix_umount >/dev/null 2>&1
    case "${MATRIX_TYPE}" in
    ext4)
        matrix_require_tools resize2fs
        resize2fs "${MATRIX_DEV}" >"${log}" 2>&1
        _matrix_record "resize2fs offline" $? "${log}"
        ;;
    xfs)
        printf 'xfs cannot be resized while unmounted\n' >"${log}"
        _matrix_record "" 127 "${log}"
        ;;
    btrfs)
        printf 'btrfs filesystem resize needs a mounted filesystem\n' >"${log}"
        _matrix_record "" 127 "${log}"
        ;;
    vfat)
        printf 'vfat has no offline resize tool in the distro\n' >"${log}"
        _matrix_record "" 127 "${log}"
        ;;
    tmpfs)
        printf 'tmpfs exists only while mounted; remount,size= is the only resize path\n' >"${log}"
        _matrix_record "" 127 "${log}"
        ;;
    esac
    return 0
}

# 标签与 UUID：设置标签、读回标签与 UUID；tmpfs 没有持久标签/UUID。
MATRIX_LABEL=""
MATRIX_LABEL_READBACK=""
MATRIX_UUID=""

function matrix_fs_label_uuid() {
    local label=$1 log="${TEST_DIR}/label.log"
    MATRIX_LABEL=${label}
    case "${MATRIX_TYPE}" in
    ext4)
        matrix_require_tools e2label blkid
        e2label "${MATRIX_DEV}" "${label}" >"${log}" 2>&1
        MATRIX_RC=$?
        MATRIX_LABEL_READBACK=$(e2label "${MATRIX_DEV}" 2>/dev/null)
        MATRIX_UUID=$(blkid -o value -s UUID "${MATRIX_DEV}" 2>/dev/null)
        _matrix_record "e2label" "${MATRIX_RC}" "${log}"
        ;;
    xfs)
        matrix_require_tools xfs_admin blkid
        xfs_admin -L "${label}" "${MATRIX_DEV}" >"${log}" 2>&1
        MATRIX_RC=$?
        MATRIX_LABEL_READBACK=$(xfs_admin -l "${MATRIX_DEV}" 2>/dev/null | sed -n 's/^label = //p')
        MATRIX_UUID=$(blkid -o value -s UUID "${MATRIX_DEV}" 2>/dev/null)
        _matrix_record "xfs_admin -L" "${MATRIX_RC}" "${log}"
        ;;
    btrfs)
        matrix_require_tools btrfs blkid
        btrfs filesystem label "${MATRIX_DEV}" "${label}" >"${log}" 2>&1
        MATRIX_RC=$?
        MATRIX_LABEL_READBACK=$(btrfs filesystem label "${MATRIX_DEV}" 2>/dev/null)
        MATRIX_UUID=$(blkid -o value -s UUID "${MATRIX_DEV}" 2>/dev/null)
        _matrix_record "btrfs filesystem label" "${MATRIX_RC}" "${log}"
        ;;
    vfat)
        matrix_require_tools fatlabel blkid
        fatlabel "${MATRIX_DEV}" "${label}" >"${log}" 2>&1
        MATRIX_RC=$?
        MATRIX_LABEL_READBACK=$(fatlabel "${MATRIX_DEV}" 2>/dev/null)
        MATRIX_UUID=$(blkid -o value -s UUID "${MATRIX_DEV}" 2>/dev/null)
        _matrix_record "fatlabel" "${MATRIX_RC}" "${log}"
        ;;
    tmpfs)
        printf 'tmpfs has no on-disk label or UUID\n' >"${log}"
        MATRIX_LABEL_READBACK=""
        MATRIX_UUID=$(findmnt -rno SOURCE "${MATRIX_MNT}" 2>/dev/null)
        _matrix_record "" 127 "${log}"
        ;;
    esac
    return 0
}

# 只读坏块扫描：默认（无 -n/-w）是只读测试；记录 rc 与坏块数。
MATRIX_BAD_COUNT=""

function matrix_fs_badblocks() {
    local log="${TEST_DIR}/badblocks.log" list="${TEST_DIR}/bad.list"
    : >"${list}"
    if [ "${MATRIX_TYPE}" = "tmpfs" ] || [ ! -b "${MATRIX_DEV}" ]; then
        printf 'no block device to scan for %s\n' "${MATRIX_TYPE}" >"${log}"
        _matrix_record "" 127 "${log}"
        MATRIX_BAD_COUNT=""
        return 0
    fi
    matrix_require_tools badblocks
    badblocks -s -b 4096 -c 64 -o "${list}" "${MATRIX_DEV}" >"${log}" 2>&1
    MATRIX_RC=$?
    MATRIX_BAD_COUNT=$(wc -l <"${list}" 2>/dev/null)
    _matrix_record "badblocks -s -b 4096" "${MATRIX_RC}" "${log}"
    return 0
}

# 配额挂载选项：按 fs 的合法写法挂载，读回 findmnt 的 options。
MATRIX_MOUNT_OPTS=""

function matrix_fs_quota_mount() {
    case "${MATRIX_TYPE}" in
    ext4)
        matrix_mount_now -o usrquota,grpquota
        ;;
    xfs)
        matrix_mount_now -o uquota,gquota
        ;;
    btrfs)
        matrix_mount_now -o quota
        ;;
    vfat | tmpfs)
        matrix_mount_now -o quota
        ;;
    *)
        matrix_mount_now -o quota
        ;;
    esac
    MATRIX_MOUNT_OPTS=$(findmnt -rno OPTIONS -T "${MATRIX_MNT}" 2>/dev/null)
    LOG_INFO "quota_mount: rc=${MATRIX_RC} options='${MATRIX_MOUNT_OPTS}'"
    return 0
}
