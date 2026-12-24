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
# @Desc   : log-tamper-w2 域私有 helper：文件属主/权限判定、journald 生效配置读取。
#           不是用例脚本（_lib.sh 后缀被 check_suite_cases.py 排除）。
#           本文件不放 CHECK_RESULT：判定只写在用例里。
# #############################################

# 权限判定：$1=路径 $2=期望属主 $3=期望属组（空表示不校验） $4=禁止的权限位掩码（八进制）
# 输出 "ok" 或 "bad:owner:group:mode" 或 "missing"。
function ltw2_perm_verdict() {
    local path=$1 want_owner=$2 want_group=$3 forbid=$4 meta owner group mode
    if [ ! -e "${path}" ]; then
        printf 'missing'
        return 0
    fi
    meta=$(timeout 10 stat -c '%U %G %a' "${path}" 2>/dev/null)
    owner=$(printf '%s' "${meta}" | awk '{print $1}')
    group=$(printf '%s' "${meta}" | awk '{print $2}')
    mode=$(printf '%s' "${meta}" | awk '{print $3}')
    if [ "${owner}" != "${want_owner}" ]; then
        printf 'bad:%s:%s:%s' "${owner:-?}" "${group:-?}" "${mode:-?}"
        return 0
    fi
    if [ -n "${want_group}" ] && [ "${group}" != "${want_group}" ]; then
        printf 'bad:%s:%s:%s' "${owner:-?}" "${group:-?}" "${mode:-?}"
        return 0
    fi
    case "${mode}" in
        '' | *[!0-7]*)
            printf 'bad:%s:%s:%s' "${owner:-?}" "${group:-?}" "${mode:-?}"
            return 0
            ;;
    esac
    if [ $((0${mode} & ${forbid})) -ne 0 ]; then
        printf 'bad:%s:%s:%s' "${owner}" "${group}" "${mode}"
        return 0
    fi
    printf 'ok'
}

# 审计被内核 cmdline 关闭时打一行固定文本，便于报告自动分桶（归既有 issue #14）。
# 触发条件：/proc/cmdline 含 audit=0，或 auditctl -s 因 netlink 不可用而失败。
# 只打标记，不改判定：相关用例仍按发行版问题判红。
function ltw2_note_audit_disabled() {
    local cmdline="" reason="" err="" rc=0
    if [ -r /proc/cmdline ]; then
        cmdline=$(timeout 10 tr '\n' ' ' </proc/cmdline 2>/dev/null)
        case " ${cmdline} " in
            *' audit=0 '*) reason="cmdline-audit=0" ;;
        esac
    fi
    if [ -z "${reason}" ] && command -v auditctl >/dev/null 2>&1; then
        err=$(timeout 20 auditctl -s 2>&1 >/dev/null)
        rc=$?
        if [ "${rc}" -ne 0 ] || printf '%s' "${err}" | grep -qiE 'Cannot open netlink audit socket|Operation not permitted'; then
            reason="auditctl-netlink-unavailable"
        fi
    fi
    if [ -n "${reason}" ]; then
        printf 'AUDIT_DISABLED_BY_CMDLINE audit=0\n'
        LOG_WARN "审计子系统不可用 (${reason}); 该用例按发行版问题保持红, 报告归 issue #14"
    fi
}

# journald 生效配置：把主配置与 drop-in 合并后按 `systemd-analyze cat-config` 的口径读取。
# 该命令不可用时退回只读 /etc/systemd/journald.conf，并在日志里注明来源。
# 参数: $1=输出文件
function ltw2_journald_config() {
    local out=$1
    if command -v systemd-analyze >/dev/null 2>&1 &&
        timeout 30 systemd-analyze cat-config systemd/journald.conf >"${out}" 2>"${out}.err"; then
        LOG_INFO "journald 配置来源: systemd-analyze cat-config (含 drop-in)"
        return 0
    fi
    if [ -r /etc/systemd/journald.conf ]; then
        timeout 10 cp -f /etc/systemd/journald.conf "${out}"
        LOG_WARN "systemd-analyze cat-config 不可用, 退回只读 /etc/systemd/journald.conf (可能缺 drop-in): $(tr '\n' ' ' <"${out}.err" 2>/dev/null | head -c 200)"
        return 0
    fi
    LOG_ERROR "前置缺失: 既不能用 systemd-analyze cat-config, 也没有 /etc/systemd/journald.conf"
    exit 1
}

# 从 journald 配置文本里取某键的最后一次赋值（drop-in 覆盖主配置，后者优先）。
# 参数: $1=配置文件 $2=键名
function ltw2_journald_get() {
    local conf=$1 key=$2
    awk -v k="${key}" '
        /^[[:space:]]*#/ { next }
        {
            line = $0
            if (line ~ "^[[:space:]]*" k "[[:space:]]*=") {
                sub("^[[:space:]]*" k "[[:space:]]*=[[:space:]]*", "", line)
                gsub(/[[:space:]]+$/, "", line)
                value = line
            }
        }
        END { print value }
    ' "${conf}" 2>/dev/null
}
