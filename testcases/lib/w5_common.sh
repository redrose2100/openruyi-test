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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   wave5 套件共用件：工具预装、证据取行、/proc 字段与回收。
#
# 工具缺失先按 tool -> package 装上，装不上判红：
#   - 包在仓库但装失败 -> 红，证据含安装 rc 与日志尾 5 行；
#   - 包不在仓库     -> 红，证据含 dnf list --available 原文。
# 只有"设备/内核能力在本环境不存在"（loop、overlay 挂载失败于 EPERM 等）才 255。
# #############################################

W5_TOOL_LOG_DIR="${W5_TOOL_LOG_DIR:-/tmp/ft_w5_tools}"
W5_EVIDENCE_LIMIT=400

# tool -> source package。空串表示没有映射，调用方按打包缺口判红。
function w5_pkg_for_tool() {
    case $1 in
    mdadm) printf '%s' mdadm ;;
    pvcreate | pvdisplay | pvremove | vgcreate | vgdisplay | vgremove | lvcreate | lvdisplay | \
        lvremove | lvconvert | lvs | vgs | pvs | lvrename | pvscan | vgchange) printf '%s' lvm2 ;;
    dmsetup) printf '%s' device-mapper ;;
    chrt | taskset | ionice | setpriv | unshare | nsenter | flock | prlimit | lsns | runuser) printf '%s' util-linux ;;
    ss | ip | bridge | tc) printf '%s' iproute2 ;;
    ping | ping6) printf '%s' iputils ;;
    python3) printf '%s' python3 ;;
    systemctl | systemd-run) printf '%s' systemd ;;
    awk) printf '%s' gawk ;;
    truncate | timeout | md5sum | stat | dd | sync | seq | install | mktemp | df | du) printf '%s' coreutils ;;
    modprobe | lsmod) printf '%s' kmod ;;
    *) printf '' ;;
    esac
}

function w5_evidence() {
    local file=$1
    if [ ! -r "${file}" ]; then
        printf '<unreadable:%s>' "${file}"
        return 0
    fi
    tr '\n' '|' <"${file}" | head -c "${W5_EVIDENCE_LIMIT}"
}

# 仓库里是否真的有这个包（输出原文进证据，rc 放 W5_LIST_RC）。
function w5_pkg_available() {
    local pkg=$1 out line
    out=$(dnf -q list --available "${pkg}" 2>&1)
    W5_LIST_RC=$?
    W5_LIST_OUT=${out}
    while IFS= read -r line; do
        case "${line}" in
        "${pkg}".* | "${pkg}"-* | "${pkg} "*) return 0 ;;
        esac
    done <<<"${out}"
    return 1
}

# w5_install_pkg <pkg>：装上或判红；成功返回 0。
function w5_install_pkg() {
    local pkg=$1 log rc tail5
    if rpm -q "${pkg}" >/dev/null 2>&1; then
        return 0
    fi
    mkdir -p "${W5_TOOL_LOG_DIR}" >/dev/null 2>&1
    log="${W5_TOOL_LOG_DIR}/${pkg//[^A-Za-z0-9_.-]/_}.log"
    if [ "$(type -t DNF_INSTALL)" = "function" ]; then
        (DNF_INSTALL "${pkg}") >"${log}" 2>&1
        rc=$?
    else
        dnf -y install "${pkg}" >"${log}" 2>&1
        rc=$?
    fi
    if [ "${rc}" -eq 0 ] && rpm -q "${pkg}" >/dev/null 2>&1; then
        LOG_INFO "w5_install_pkg: ${pkg} installed (log ${log})"
        return 0
    fi
    tail5=$(tail -n 5 "${log}" 2>/dev/null | tr '\n' '|')
    if w5_pkg_available "${pkg}"; then
        LOG_ERROR "Precondition failed: package '${pkg}' is in the configured repositories but installation failed rc=${rc}; last5='${tail5}'"
        exit 1
    fi
    LOG_ERROR "Precondition failed: package '${pkg}' is not in the configured repositories; dnf list --available rc=${W5_LIST_RC} output='$(printf '%s' "${W5_LIST_OUT}" | tr '\n' '|' | head -c 600)'; install rc=${rc} last5='${tail5}'"
    exit 1
}

# w5_require_tools <tool...>：缺谁装谁，装后仍缺判红。
function w5_require_tools() {
    local tool pkg
    for tool in "$@"; do
        command -v "${tool}" >/dev/null 2>&1 && continue
        pkg=$(w5_pkg_for_tool "${tool}")
        if [ -z "${pkg}" ]; then
            LOG_ERROR "Precondition failed: command '${tool}' missing and no tool -> package mapping exists (command -v ${tool} output='$(command -v "${tool}" 2>&1)')"
            exit 1
        fi
        LOG_INFO "w5_require_tools: installing ${pkg} for missing tool ${tool}"
        w5_install_pkg "${pkg}"
        if ! command -v "${tool}" >/dev/null 2>&1; then
            LOG_ERROR "Precondition failed: tool '${tool}' still missing after installing ${pkg}"
            exit 1
        fi
    done
    return 0
}

# 环境确实没有该内核能力时唯一的跳过出口；reason 必须是固定枚举值。
function w5_skip() {
    local reason=$1
    shift
    LOG_WARN "environment cannot construct this scenario: $*"
    printf 'skip_reason=%s' "${reason}"
    if [ $# -gt 0 ]; then
        printf ' %s' "$*"
    fi
    printf '\n'
    exit 255
}

# /proc/<pid>/stat 的第 n 个字段（跳过 comm 里的空格：先切掉 comm 段）。
function w5_stat_field() {
    local pid=$1 field=$2
    awk -v n="${field}" '{sub(/^.*\) /, ""); print $n}' "/proc/${pid}/stat" 2>/dev/null
}

# /proc/<pid>/status 里某个键的值。
function w5_status_field() {
    local pid=$1 key=$2
    awk -v k="${key}" '$1 == k":" {print $2}' "/proc/${pid}/status" 2>/dev/null
}

# 等一个进程消失，最多 <tries> 个 0.1s；用于 cgroup.kill / SIGKILL 之后取证据。
function w5_wait_gone() {
    local pid=$1 tries=${2-50}
    while [ "${tries}" -gt 0 ]; do
        [ -d "/proc/${pid}" ] || return 0
        sleep 0.1
        tries=$((tries - 1))
    done
    [ -d "/proc/${pid}" ] && return 1
    return 0
}

# 等某个文件出现指定内容，最多 <tries> 个 0.1s；缺失返回 1（由调用方断言）。
function w5_wait_grep() {
    local pattern=$1 file=$2 tries=${3-50}
    while [ "${tries}" -gt 0 ]; do
        grep -q -- "${pattern}" "${file}" 2>/dev/null && return 0
        sleep 0.1
        tries=$((tries - 1))
    done
    grep -q -- "${pattern}" "${file}" 2>/dev/null
    return $?
}

# 某个 PID 的直接子进程列表（procps 不在镜像里，直接看 /proc/*/stat 的 ppid）。
function w5_child_of() {
    local parent=$1 p pid ppid
    for p in /proc/[0-9]*; do
        pid=${p#/proc/}
        ppid=$(awk '{sub(/^.*\) /, ""); print $2}' "${p}/stat" 2>/dev/null)
        [ "${ppid}" = "${parent}" ] && printf '%s\n' "${pid}"
    done
}

# 进程是否存活（僵尸也算已退出，取 stat 第 3 字段 Z）。
function w5_alive() {
    local pid=$1 state
    state=$(w5_stat_field "${pid}" 1)
    [ -n "${state}" ] && [ "${state}" != "Z" ]
}
