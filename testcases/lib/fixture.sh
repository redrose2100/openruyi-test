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
# @Desc      :   function-test 共用临时对象：镜像、loop、挂载点、临时用户。
#
# 用法（结果放全局变量，不要用命令替换，否则 FIXTURE_LIST 的登记会丢在子 shell 里）：
#   source "${OET_PATH}/testcases/lib/fixture.sh"
#   tmp_disk 64M pgdata            # 成功后 TMP_DISK_PATH=/tmp/ftdisk.XXXX/pgdata.img
#   loop_dev "${TMP_DISK_PATH}"    # 成功后 LOOP_DEV=/dev/loopN
#   mount_point "${LOOP_DEV}"      # 成功后 MOUNT_POINT=/tmp/ftmnt.XXXX
#   tmp_user ft_batch1_user        # 成功后 TMP_USER=ft_batch1_user
#   cleanup_fixture                # post_test 里无条件调用，按登记逆序拆
#
# 每个创建函数只在成功之后登记，清理函数幂等（对象已不存在时返回 0），
# post_test 因此可以无条件执行，不需要判断上一步是否成功。
# #############################################

FIXTURE_LIST=()

function _fixture_register() {
    FIXTURE_LIST+=("$1")
}

# 解除设备上的全部挂载点（挂载点登记之外的残留，例如子挂载）。
function _fixture_umount_device() {
    local dev=$1
    local target
    for target in $(findmnt -rno TARGET -S "${dev}" 2>/dev/null); do
        umount -f "${target}" >/dev/null 2>&1 || umount -l "${target}" >/dev/null 2>&1
    done
    return 0
}

# tmp_disk <size> [tag]：在 /tmp 下建稀疏镜像，不真实占用 size 的空间。
function tmp_disk() {
    local size=${1-64M}
    local tag=${2-disk}
    local dir
    TMP_DISK_PATH=""
    dir=$(mktemp -d "${TMPDIR:-/tmp}/ftdisk.XXXXXX") || {
        LOG_ERROR "tmp_disk: mktemp -d failed, cannot create ${size} image"
        return 1
    }
    TMP_DISK_PATH="${dir}/${tag}.img"
    if ! truncate -s "${size}" "${TMP_DISK_PATH}"; then
        LOG_ERROR "tmp_disk: truncate -s ${size} ${TMP_DISK_PATH} failed"
        return 1
    fi
    _fixture_register "dir:${dir}"
    LOG_INFO "tmp_disk: ${TMP_DISK_PATH} (${size}, sparse)"
    return 0
}

# loop_dev <image>：绑定空闲 loop 设备。无 loop 支持时返回 1，由调用方判 skip。
function loop_dev() {
    local image=$1
    LOOP_DEV=""
    if [ ! -f "${image}" ]; then
        LOG_ERROR "loop_dev: image ${image} does not exist"
        return 1
    fi
    LOOP_DEV=$(losetup --show -f "${image}" 2>/dev/null)
    if [ -z "${LOOP_DEV}" ] || [ ! -b "${LOOP_DEV}" ]; then
        LOOP_DEV=""
        return 1
    fi
    _fixture_register "loop:${LOOP_DEV}"
    LOG_INFO "loop_dev: ${LOOP_DEV} -> ${image}"
    return 0
}

# mount_point <device> [fstype]：长度零的 mkdir + mount。
function mount_point() {
    local dev=$1
    local fstype=${2-}
    local dir
    MOUNT_POINT=""
    if [ ! -b "${dev}" ]; then
        LOG_ERROR "mount_point: ${dev} is not a block device"
        return 1
    fi
    dir=$(mktemp -d "${TMPDIR:-/tmp}/ftmnt.XXXXXX") || {
        LOG_ERROR "mount_point: mktemp -d failed"
        return 1
    }
    if [ -n "${fstype}" ]; then
        mount -t "${fstype}" "${dev}" "${dir}" >/dev/null 2>&1 || {
            LOG_ERROR "mount_point: mount -t ${fstype} ${dev} ${dir} failed"
            rmdir "${dir}" >/dev/null 2>&1
            return 1
        }
    else
        mount "${dev}" "${dir}" >/dev/null 2>&1 || {
            LOG_ERROR "mount_point: mount ${dev} ${dir} failed"
            rmdir "${dir}" >/dev/null 2>&1
            return 1
        }
    fi
    MOUNT_POINT="${dir}"
    _fixture_register "mount:${dir}"
    LOG_INFO "mount_point: ${dev} -> ${dir}"
    return 0
}

# tmp_user [name]：建一个不可登录的临时系统用户；同名用户已存在时先删掉（残留清理）。
function tmp_user() {
    local name=${1-ft_tmp_user}
    TMP_USER=""
    if id -u "${name}" >/dev/null 2>&1; then
        userdel -f "${name}" >/dev/null 2>&1
        if id -u "${name}" >/dev/null 2>&1; then
            LOG_ERROR "tmp_user: stale user ${name} exists and cannot be removed"
            return 1
        fi
    fi
    if ! useradd -M -s /sbin/nologin "${name}"; then
        LOG_ERROR "tmp_user: useradd -M -s /sbin/nologin ${name} failed"
        return 1
    fi
    TMP_USER="${name}"
    _fixture_register "user:${name}"
    LOG_INFO "tmp_user: ${name}"
    return 0
}

# 逆序拆：先卸载（mount 登记晚于 loop），再解 loop，最后删目录/用户。
function cleanup_fixture() {
    local index entry kind target
    local rc=0
    index=${#FIXTURE_LIST[@]}
    while [ "${index}" -gt 0 ]; do
        index=$((index - 1))
        entry=${FIXTURE_LIST[${index}]}
        kind=${entry%%:*}
        target=${entry#*:}
        case "${kind}" in
        mount)
            if mountpoint -q "${target}" 2>/dev/null; then
                umount -f "${target}" >/dev/null 2>&1 || umount -l "${target}" >/dev/null 2>&1
            fi
            rmdir "${target}" >/dev/null 2>&1 || rc=1
            ;;
        loop)
            _fixture_umount_device "${target}"
            if [ -b "${target}" ]; then
                losetup -d "${target}" >/dev/null 2>&1 || {
                    LOG_WARN "cleanup_fixture: losetup -d ${target} failed"
                    rc=1
                }
            fi
            ;;
        user)
            if id -u "${target}" >/dev/null 2>&1; then
                userdel -f "${target}" >/dev/null 2>&1 || {
                    LOG_WARN "cleanup_fixture: userdel ${target} failed"
                    rc=1
                }
            fi
            ;;
        dir)
            rm -rf "${target}" >/dev/null 2>&1 || rc=1
            ;;
        *)
            LOG_WARN "cleanup_fixture: unknown fixture kind '${kind}' (${entry})"
            ;;
        esac
    done
    FIXTURE_LIST=()
    if [ "${rc}" -ne 0 ]; then
        LOG_WARN "cleanup_fixture: some fixtures could not be removed, see warnings above"
    fi
    return 0
}

# RPM 构建夹具：用例需要的 rpm 必须由本仓/本机构建，不从外站拉。
# _topdir 指到临时目录，产物与日志随 cleanup_fixture 一起删。
RPM_TOPDIR=""
RPMBUILD_LOG=""

function rpmbuild_tree() {
    # 构建工具属于本发行版仓库里的包，缺了就装；装不上返回 1，由用例判红。
    if ! command -v rpmbuild >/dev/null 2>&1; then
        if ! dnf -y install rpm-build >"${TMPDIR:-/tmp}/oeft_rpmbuild_install.log" 2>&1; then
            LOG_ERROR "rpmbuild_tree: dnf install rpm-build failed: $(tail -n 5 "${TMPDIR:-/tmp}/oeft_rpmbuild_install.log" | tr '\n' ' ')"
            return 1
        fi
    fi
    RPM_TOPDIR=$(mktemp -d "${TMPDIR:-/tmp}/ftrpm.XXXXXX") || return 1
    mkdir -p "${RPM_TOPDIR}/SPECS" "${RPM_TOPDIR}/BUILD" "${RPM_TOPDIR}/BUILDROOT" \
        "${RPM_TOPDIR}/RPMS" "${RPM_TOPDIR}/SOURCES" "${RPM_TOPDIR}/SRPMS" || return 1
    _fixture_register "dir:${RPM_TOPDIR}"
    LOG_INFO "rpmbuild_tree: ${RPM_TOPDIR}"
    return 0
}

# rpmbuild_run <spec>：结果码放 RPMBUILD_RC，日志路径放 RPMBUILD_LOG。
function rpmbuild_run() {
    local spec=$1
    RPMBUILD_LOG="${RPM_TOPDIR:-/tmp}/rpmbuild.log"
    if [ -z "${RPM_TOPDIR}" ] || [ ! -f "${spec}" ]; then
        RPMBUILD_RC=1
        printf 'rpmbuild_run: missing topdir or spec %s\n' "${spec}" >"${RPMBUILD_LOG}"
        return 1
    fi
    rpmbuild -bb --define "_topdir ${RPM_TOPDIR}" --define "_rpmdir ${RPM_TOPDIR}/RPMS" \
        "${spec}" >"${RPMBUILD_LOG}" 2>&1
    RPMBUILD_RC=$?
    return "${RPMBUILD_RC}"
}

# 在构建输出里找指定 name-version 的 rpm，命中第一条即打印路径。
function rpmbuild_find() {
    local pattern=$1
    find "${RPM_TOPDIR}/RPMS" -type f -name "${pattern}" 2>/dev/null | sort | head -n 1
}
# pick_repo_pkg <cand>...：从本发行版仓库里挑一个"未安装且可获取"的包放在 PICK_PKG。
# 只查一次仓库元数据（dnf list --available 支持多包名），避免逐包探测拖慢 pre_test。
# 一个都挑不到属于仓库内容缺失，判红（不是环境不可能构造）。
function pick_repo_pkg() {
    local available cand
    PICK_PKG=""
    available=$(dnf -q list --available "$@" 2>/dev/null |
        awk 'NR > 1 && NF >= 3 {print $1}' | cut -d. -f1 | sort -u)
    for cand in "$@"; do
        rpm -q "${cand}" >/dev/null 2>&1 && continue
        if printf '%s\n' "${available}" | grep -qx -- "${cand}"; then
            PICK_PKG=${cand}
            break
        fi
    done
    if [ -z "${PICK_PKG}" ]; then
        LOG_ERROR "Precondition failed: none of [$*] is both uninstalled and available in the configured repositories"
        return 1
    fi
    LOG_INFO "pick_repo_pkg: ${PICK_PKG}"
    return 0
}

# 本环境不可能构造的场景：唯一允许的跳过出口。必须打独立一行 skip_reason=<枚举值>。
# 包/配置缺失、命令不存在都不走这里（由 assert.sh 的 require_* 判红）。
function fixture_skip() {
    local reason=$1
    shift
    printf 'skip_reason=%s' "${reason}"
    if [ $# -gt 0 ]; then
        printf ' %s' "$*"
    fi
    printf '\n'
    LOG_INFO "skip_reason=${reason} $*"
    exit 255
}
