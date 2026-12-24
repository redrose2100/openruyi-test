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
# @Desc      :   matrix 套件的工具预装：先装包，装完仍不可用才判红。
#
# 镜像精简，"工具没装"不是发行版缺陷。这里按 tool -> package 映射先 DNF_INSTALL：
#   - 安装成功且 command -v 通过 -> 继续；
#   - 包在仓库但安装失败        -> 红，证据含安装 rc 与日志尾 5 行；
#   - 包不在仓库              -> 红，证据含 dnf list --available 原始输出（打包缺口）。
# 未预装工具的用例不再用 require_cmd 直接判红。
# #############################################

MATRIX_TOOL_STATE_DIR="${MATRIX_TOOL_STATE_DIR:-/tmp/ft_matrix_tools}"
MATRIX_TOOL_EVIDENCE=""

# tool -> source package；返回空串表示没有映射（调用方判红并给出 command -v 原文）。
function matrix_pkg_for_tool() {
    case $1 in
    mkfs.xfs | xfs_repair | xfs_admin | xfs_growfs | xfs_quota | xfs_db) printf '%s' xfsprogs ;;
    mkfs.btrfs | btrfs) printf '%s' btrfs-progs ;;
    mkfs.ext4 | e2fsck | e2label | resize2fs | tune2fs | dumpe2fs | badblocks) printf '%s' e2fsprogs ;;
    mkfs.vfat | fsck.fat | fatlabel) printf '%s' dosfstools ;;
    quotacheck | quotaon | quotaoff | setquota | repquota | quota) printf '%s' quota ;;
    findmnt | losetup | blkid | lsblk | mount | umount | mountpoint | runuser | wipefs) printf '%s' util-linux ;;
    modprobe) printf '%s' kmod ;;
    python3) printf '%s' python3 ;;
    systemctl | systemd-run) printf '%s' systemd ;;
    awk) printf '%s' gawk ;;
    grep) printf '%s' grep ;;
    sed) printf '%s' sed ;;
    bash) printf '%s' bash ;;
    useradd | userdel | groupadd | groupdel) printf '%s' shadow-utils ;;
    truncate | sleep | cat | md5sum | dd | stat | date | seq | wc | head | tail | tr | cut | sort | uniq | rm | mkdir | mktemp | ls | df | sync | dirname | readlink) printf '%s' coreutils ;;
    *) printf '' ;;
    esac
}

function _matrix_tool_log_path() {
    mkdir -p "${MATRIX_TOOL_STATE_DIR}" >/dev/null 2>&1
    printf '%s/%s.log' "${MATRIX_TOOL_STATE_DIR}" "${1//[^A-Za-z0-9_.-]/_}"
}

# 包是否在已配置仓库里；输出原始 dnf 文本，rc 放 MATRIX_LIST_RC。
function _matrix_pkg_available() {
    local pkg=$1 out
    local line
    out=$(dnf -q list --available "${pkg}" 2>&1)
    MATRIX_LIST_RC=$?
    MATRIX_LIST_OUT=${out}
    while IFS= read -r line; do
        case "${line}" in
        "${pkg}".* | "${pkg}"-* | "${pkg} "*) return 0 ;;
        esac
    done <<<"${out}"
    return 1
}

# matrix_install_package <pkg>：装上或判红；成功返回 0。
function matrix_install_package() {
    local pkg=$1 log rc tail5
    if rpm -q "${pkg}" >/dev/null 2>&1; then
        LOG_INFO "matrix_install_package: ${pkg} already installed"
        return 0
    fi
    log=$(_matrix_tool_log_path "${pkg}")
    # DNF_INSTALL 失败时退出码随实现不同（python 变体 255 / shell 变体 1），
    # 用子 shell 才能把 rc 与输出留在证据里，随后由本函数判红。
    # 注意：子 shell 里 __installed_pkgs 的改动不会回传，故依赖本函数装包的用例
    #      不得在 post_test 里调用 DNF_REMOVE（包会留在机器上）。
    if [ "$(type -t DNF_INSTALL)" = "function" ]; then
        (DNF_INSTALL "${pkg}") >"${log}" 2>&1
        rc=$?
    else
        dnf -y install "${pkg}" >"${log}" 2>&1
        rc=$?
    fi
    if [ "${rc}" -eq 0 ] && rpm -q "${pkg}" >/dev/null 2>&1; then
        LOG_INFO "matrix_install_package: ${pkg} installed (log ${log}, rc=0)"
        return 0
    fi
    tail5=$(tail -n 5 "${log}" 2>/dev/null | tr '\n' '|')
    if _matrix_pkg_available "${pkg}"; then
        LOG_ERROR "Precondition failed: package '${pkg}' is available in the configured repositories but DNF_INSTALL failed rc=${rc}; last5='${tail5}'"
        LOG_ERROR "dnf list --available ${pkg} rc=${MATRIX_LIST_RC} output='$(printf '%s' "${MATRIX_LIST_OUT}" | tr '\n' '|' | head -c 600)'"
        exit 1
    fi
    LOG_ERROR "Precondition failed: package '${pkg}' is not in the configured repositories (dnf list --available rc=${MATRIX_LIST_RC}, output='$(printf '%s' "${MATRIX_LIST_OUT}" | tr '\n' '|' | head -c 600)'); DNF_INSTALL rc=${rc} last5='${tail5}'"
    exit 1
}

# matrix_require_tools <tool...>：缺谁装谁，装后仍缺判红。
function matrix_require_tools() {
    local tool pkg log
    local -a missing_tools=() missing_pkgs=()
    for tool in "$@"; do
        command -v "${tool}" >/dev/null 2>&1 && continue
        pkg=$(matrix_pkg_for_tool "${tool}")
        if [ -z "${pkg}" ]; then
            LOG_ERROR "Precondition failed: command '${tool}' missing and no tool -> package mapping exists (command -v ${tool} output='$(command -v "${tool}" 2>&1)')"
            exit 1
        fi
        missing_tools+=("${tool}")
        case " ${missing_pkgs[*]} " in
        *" ${pkg} "*) ;;
        *) missing_pkgs+=("${pkg}") ;;
        esac
    done
    if [ "${#missing_tools[@]}" -eq 0 ]; then
        return 0
    fi
    LOG_INFO "matrix_require_tools: installing packages for missing tools: ${missing_pkgs[*]} (tools: ${missing_tools[*]})"
    for pkg in "${missing_pkgs[@]}"; do
        matrix_install_package "${pkg}"
    done
    for tool in "${missing_tools[@]}"; do
        if ! command -v "${tool}" >/dev/null 2>&1; then
            log=$(_matrix_tool_log_path "$(matrix_pkg_for_tool "${tool}")")
            LOG_ERROR "Precondition failed: tool '${tool}' still missing after installing its package; command -v rc=$?; install log='$(tail -n 5 "${log}" 2>/dev/null | tr '\n' '|')'"
            exit 1
        fi
    done
    LOG_INFO "matrix_require_tools: all requested tools present"
    return 0
}
