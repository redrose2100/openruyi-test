#!/usr/bin/bash
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
#
# 包级检查实现。三个用例只调用这里的函数，不复制逻辑：
#   install_pkg <pkg>   dnf install / rpm -V / dnf remove / 文件消失
#   check_entries <pkg> rpm -ql 里每个可执行文件存在、可执行、--version 与 --help 返回 0
#   check_conf <pkg>    rpm -qc 列出的配置文件存在且可读；包内 systemd unit 按
#                       LoadState(loaded) -> ConditionResult(no 则记录后不启动) -> start+active 三态判定
#
# 跳过约定：只有“环境前置不满足”才 exit 255，并在单独一行打 skip_reason=<原因>。
# 包缺失、文件缺失、命令非 0 一律走 CHECK_RESULT 判红。

PKGCHECK_ROOT=${PKGCHECK_ROOT:-/tmp/pkgcheck}
PKGCHECK_TIMEOUT=${PKGCHECK_TIMEOUT:-30}

function pkgcheck_workspace() {
    printf '%s/%s' "${PKGCHECK_ROOT}" "${PKG}"
}

# 环境前置不满足：原因独立一行（机器可读），随后 255 = mugen 的 skipped。
function pkgcheck_skip() {
    local reason=$1
    printf 'skip_reason=%s\n' "${reason}"
    LOG_WARN "skip: ${reason}"
    exit 255
}

function pkgcheck_init() {
    local ws
    ws=$(pkgcheck_workspace)
    rm -rf "${ws}"
    mkdir -p "${ws}"
}

# 失败时同时打出实测值与期望值；通过时不刷屏。CHECK_RESULT 负责计数与最终退出码。
function pkgcheck_assert() {
    local expect=$1
    local actual=$2
    local desc=$3
    if [ "${actual}" = "${expect}" ]; then
        return 0
    fi
    LOG_ERROR "FAIL ${desc}: 期望=${expect} 实测=${actual}"
    CHECK_RESULT "${actual}" "${expect}" 0 "FAIL ${desc}: 期望=${expect} 实测=${actual}"
}

function pkgcheck_installed() {
    local pkg=$1
    rpm -q "${pkg}" >/dev/null 2>&1
}

# 保证包已安装：已装则直接用，未装则现装并在 post_test 里卸掉。
function pkgcheck_ensure_installed() {
    local pkg=$1
    local ws rc
    ws=$(pkgcheck_workspace)
    mkdir -p "${ws}"

    if pkgcheck_installed "${pkg}"; then
        LOG_INFO "${pkg} 已在基线镜像中，直接检查"
        return 0
    fi

    LOG_INFO "安装 ${pkg}（用例结束时卸掉）"
    dnf -y install "${pkg}" >"${ws}/ensure-install.log" 2>&1
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "dnf install ${pkg} 失败，实测 rc=${rc}，期望 rc=0"
        tail -n 40 "${ws}/ensure-install.log"
        if pkgcheck_installed "${pkg}"; then
            : >"${ws}/installed_by_us"
        fi
        CHECK_RESULT "${rc}" 0 0 "dnf install ${pkg} 失败：期望 rc=0 实测 rc=${rc}"
        return 1
    fi
    : >"${ws}/installed_by_us"
    LOG_INFO "dnf install ${pkg} 成功"
    return 0
}

# 用例 1：安装成功 -> rpm -V 干净 -> 卸载后包内文件消失。
function install_pkg() {
    local pkg=$1
    local ws rc out
    ws=$(pkgcheck_workspace)
    mkdir -p "${ws}"

    if pkgcheck_installed "${pkg}"; then
        pkgcheck_skip "package ${pkg} is already installed in the base image; install/remove delta cannot be observed"
    fi

    LOG_INFO "dnf install ${pkg}"
    dnf -y install "${pkg}" >"${ws}/install.log" 2>&1
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "dnf install ${pkg} 失败，实测 rc=${rc}，期望 rc=0"
        tail -n 40 "${ws}/install.log"
        if pkgcheck_installed "${pkg}"; then
            : >"${ws}/installed_by_us"
        fi
    fi
    pkgcheck_assert 0 "${rc}" "dnf install ${pkg} 返回码"
    if [ "${rc}" -ne 0 ]; then
        return 1
    fi

    rpm -q "${pkg}" >/dev/null 2>&1
    pkgcheck_assert 0 "$?" "dnf install 后 rpm -q ${pkg} 返回码"
    if [ ! -f "${ws}/installed_by_us" ] && pkgcheck_installed "${pkg}"; then
        : >"${ws}/installed_by_us"
    fi

    out=$(rpm -V "${pkg}" 2>&1)
    rc=$?
    pkgcheck_assert 0 "${rc}" "rpm -V ${pkg} 返回码"
    pkgcheck_assert "" "${out}" "rpm -V ${pkg} 输出（期望为空）"

    rpm -ql "${pkg}" >"${ws}/filelist" 2>/dev/null
    : >"${ws}/files_present"
    while IFS= read -r one_file; do
        [ -n "${one_file}" ] || continue
        [ -f "${one_file}" ] || continue
        printf '%s\n' "${one_file}" >>"${ws}/files_present"
    done <"${ws}/filelist"
    LOG_INFO "${pkg} 卸载前存在的包内普通文件 $(wc -l <"${ws}/files_present") 个"

    LOG_INFO "dnf remove ${pkg}"
    dnf -y remove "${pkg}" >"${ws}/remove.log" 2>&1
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "dnf remove ${pkg} 失败，实测 rc=${rc}，期望 rc=0"
        tail -n 40 "${ws}/remove.log"
    fi
    pkgcheck_assert 0 "${rc}" "dnf remove ${pkg} 返回码"

    rpm -q "${pkg}" >/dev/null 2>&1
    pkgcheck_assert 1 "$?" "dnf remove 后 rpm -q ${pkg} 返回码"

    while IFS= read -r one_file; do
        [ -n "${one_file}" ] || continue
        [ -e "${one_file}" ]
        pkgcheck_assert 1 "$?" "dnf remove 后文件应消失: ${one_file}"
    done <"${ws}/files_present"

    # 卸载成功：清掉“本用例装的”标记，post_test 不再重复卸载。
    rm -f "${ws}/installed_by_us"
    return 0
}

# 用例 2：rpm -ql 里每个可执行文件存在、可执行，--version 与 --help 返回 0。
function check_entries() {
    local pkg=$1
    local ws count=0 rc
    ws=$(pkgcheck_workspace)

    pkgcheck_ensure_installed "${pkg}" || return 1
    mkdir -p "${ws}"

    rpm -q --qf '[%{FILEMODES} %{FILENAMES}\n]' "${pkg}" >"${ws}/modes" 2>"${ws}/modes.err"
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "rpm -q --qf 取 ${pkg} 文件清单失败: $(cat "${ws}/modes.err")"
        CHECK_RESULT "${rc}" 0 0 "rpm -q --qf 取 ${pkg} 文件清单失败"
        return 1
    fi

    while IFS=' ' read -r mode one_file; do
        [ -n "${mode}" ] || continue
        [ -n "${one_file}" ] || continue
        case "${mode}" in
            *[!0-7]*) continue ;;
        esac
        # 目录的 0755 也带执行位，这里只取普通文件；`[ -f ]` 排除目录与设备。
        [ -f "${one_file}" ] || continue
        if [ $(( 0${mode} & 0111 )) -eq 0 ]; then
            continue
        fi
        count=$((count + 1))

        [ -x "${one_file}" ]
        pkgcheck_assert 0 "$?" "rpm 声明的可执行文件应可执行: ${one_file}"

        timeout "${PKGCHECK_TIMEOUT}" "${one_file}" --version </dev/null >/dev/null 2>&1
        pkgcheck_assert 0 "$?" "${one_file} --version 返回码"

        timeout "${PKGCHECK_TIMEOUT}" "${one_file}" --help </dev/null >/dev/null 2>&1
        pkgcheck_assert 0 "$?" "${one_file} --help 返回码"
    done <"${ws}/modes"

    LOG_INFO "${pkg} 共检查 ${count} 个可执行文件"
    return 0
}

# 多行证据压成一行：既不丢行，也不把一条失败消息撑成多行日志。
function pkgcheck_oneline() {
    awk '{ printf "%s%s", sep, $0; sep=" | " }'
}

# unit 启动失败的证据：journalctl 末 20 行（由 -n 20 截断，不在本地再截一次）。
function pkgcheck_unit_journal() {
    local unit=$1 out
    if ! command -v journalctl >/dev/null 2>&1; then
        printf 'journalctl 不可用'
        return 0
    fi
    out=$(journalctl -u "${unit}" -n 20 --no-pager 2>&1)
    if [ -z "${out}" ]; then
        printf 'journalctl 无输出'
        return 0
    fi
    printf '%s\n' "${out}" | pkgcheck_oneline
}

# 用例 3：rpm -qc 列出的配置文件存在且可读；包内 systemd unit 按三态判定：
#   LoadState != loaded      -> unit 本身不可用（not-found / bad-setting / masked），判红；
#   ConditionResult = no     -> 环境条件未满足，打印原因后不启动，不判红；
#   其余                     -> start 并断言 rc=0 且 is-active=active，失败带 journal 末 20 行。
function check_conf() {
    local pkg=$1
    local ws count=0 rc
    ws=$(pkgcheck_workspace)

    pkgcheck_ensure_installed "${pkg}" || return 1
    mkdir -p "${ws}"

    rpm -qc "${pkg}" >"${ws}/conf_files" 2>"${ws}/conf_files.err"
    rc=$?
    case "${rc}" in
        0) ;;
        1)
            # 包没有声明 %config 文件时 rpm 返回 1 且无输出，这不是失败。
            LOG_INFO "${pkg} 未声明 %config 配置文件"
            : >"${ws}/conf_files"
            ;;
        *)
            LOG_ERROR "rpm -qc ${pkg} 异常退出: $(cat "${ws}/conf_files.err")"
            CHECK_RESULT "${rc}" 0 0 "rpm -qc ${pkg} 异常退出"
            return 1
            ;;
    esac

    while IFS= read -r one_file; do
        [ -n "${one_file}" ] || continue
        count=$((count + 1))
        [ -e "${one_file}" ]
        pkgcheck_assert 0 "$?" "包声明的配置文件应存在: ${one_file}"
        [ -r "${one_file}" ]
        pkgcheck_assert 0 "$?" "包声明的配置文件应可读: ${one_file}"
    done <"${ws}/conf_files"
    LOG_INFO "${pkg} 共检查 ${count} 个配置文件"

    if rpm -ql "${pkg}" 2>/dev/null | grep -Eq '^/(usr/)?lib/systemd/system/[^/]+\.service$|^/etc/systemd/system/[^/]+\.service$'; then
        command -v systemctl >/dev/null 2>&1 ||
            pkgcheck_skip "package ${pkg} ships systemd units but systemctl is not available in this environment"
    fi

    : >"${ws}/units_started"
    while IFS= read -r one_file; do
        [ -n "${one_file}" ] || continue
        [ -f "${one_file}" ]
        pkgcheck_assert 0 "$?" "包声明的 systemd unit 文件应存在: ${one_file}"
        if [ ! -f "${one_file}" ]; then
            continue
        fi
        local unit
        unit=$(basename "${one_file}")
        case "${unit}" in
            *@.service)
                LOG_INFO "模板 unit ${unit} 没有默认实例，跳过启动"
                continue
                ;;
        esac

        # 1) unit 文件是否被 systemd 接受。LoadState 不是 loaded 时 start 注定失败，
        #    先把 unit 缺陷与环境缺失分开：stderr 一并写进失败消息（not-found 的原因在那里）。
        local load_state load_err load_rc
        load_state=$(systemctl show -p LoadState --value "${unit}" 2>"${ws}/unit-loadstate.err")
        load_rc=$?
        load_err=$(pkgcheck_oneline <"${ws}/unit-loadstate.err")
        pkgcheck_assert 0 "${load_rc}" "systemctl show -p LoadState ${unit} 返回码（stderr: ${load_err:-<空>}）"
        pkgcheck_assert loaded "${load_state}" "systemd unit ${unit} LoadState（stderr: ${load_err:-<空>}）"
        if [ "${load_rc}" -ne 0 ] || [ "${load_state}" != "loaded" ]; then
            continue
        fi

        # 4) 已 active 的 unit 不动：既不需要（重）启动，也不登记成"本用例启动的"。
        if systemctl is-active --quiet "${unit}"; then
            LOG_INFO "unit ${unit} 已 active，本次不启动"
            continue
        fi

        # 2) 环境条件未满足不是缺陷，但必须留痕，不许静默跳过。
        local cond cond_rc
        cond=$(systemctl show -p ConditionResult --value "${unit}" 2>"${ws}/unit-condition.err")
        cond_rc=$?
        pkgcheck_assert 0 "${cond_rc}" "systemctl show -p ConditionResult ${unit} 返回码"
        if [ "${cond}" = "no" ]; then
            LOG_INFO "unit ${unit} 条件未满足（ConditionResult=no），本次不启动"
            continue
        fi

        # 3) 真启动：rc=0 且 active 都要成立；失败消息带 journal 末 20 行，否则只有一行 rc 判不出归因。
        local start_rc active journal
        printf '%s\n' "${unit}" >>"${ws}/units_started"
        systemctl start "${unit}" >"${ws}/unit-start.log" 2>&1
        start_rc=$?
        active=$(systemctl is-active "${unit}" 2>/dev/null)
        journal=""
        if [ "${start_rc}" -ne 0 ] || [ "${active}" != "active" ]; then
            journal=$(pkgcheck_unit_journal "${unit}")
        fi
        pkgcheck_assert 0 "${start_rc}" "systemctl start ${unit} 返回码（journal 末 20 行: ${journal:-<空>}）"
        pkgcheck_assert active "${active}" "systemctl is-active ${unit} 输出（journal 末 20 行: ${journal:-<空>}）"
    done < <(rpm -ql "${pkg}" 2>/dev/null | grep -E '^/(usr/)?lib/systemd/system/[^/]+\.service$|^/etc/systemd/system/[^/]+\.service$')
    return 0
}

# post_test 统一清理：停掉本用例启动的 unit，卸掉本用例装的包。
function pkgcheck_cleanup() {
    local ws
    ws=$(pkgcheck_workspace)
    [ -d "${ws}" ] || return 0

    if [ -s "${ws}/units_started" ]; then
        while IFS= read -r unit; do
            [ -n "${unit}" ] || continue
            systemctl stop "${unit}" >/dev/null 2>&1 ||
                LOG_WARN "systemctl stop ${unit} 失败，请手工确认服务状态"
        done <"${ws}/units_started"
    fi

    if [ -f "${ws}/installed_by_us" ]; then
        dnf -y remove "${PKG}" >"${ws}/cleanup-remove.log" 2>&1 ||
            LOG_WARN "dnf remove ${PKG} 失败，请手工确认已卸载: $(tail -n 5 "${ws}/cleanup-remove.log")"
    fi

    rm -rf "${ws}"
    return 0
}
