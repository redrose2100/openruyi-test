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
# @Desc   : runtime-sandbox 域的公共执行层（不是用例；文件名以 _lib.sh 结尾，
#           check_suite_cases.py 按 NON_CASE_SCRIPT_SUFFIXES 排除，不计入 examples）。
#           所有 systemd 沙箱断言都通过 `systemd-run` 的临时 service 构造，
#           这里只负责：取唯一的单元名、按属性起单元、取"生效退出码"、清理单元。
# #############################################

# 最近一次 rs_run_unit 的结果：RS_RC 是 systemd-run 自身的返回码，
# RS_STATUS 是单元 ExecMainStatus（命令真正的退出码），RS_OUT 是合并输出文件。
RS_RC=""
RS_STATUS=""
RS_OUT=""

function rs_random_suffix() {
    printf '%s%s' "$$" "${RANDOM}"
}

# 单元名带 pid + $RANDOM，避免同一台机器上并发跑同批用例时互相顶掉单元。
function rs_new_unit() {
    printf 'sec-%s-%s' "$1" "$(rs_random_suffix)"
}

function rs_require_systemd() {
    local run_bin="" state=""
    run_bin=$(command -v systemd-run 2>/dev/null)
    [ -d /run/systemd/system ] && state="present" || state="absent"
    if [ -z "${run_bin}" ] || [ "${state}" != "present" ]; then
        LOG_ERROR "前置缺失: systemd 沙箱能力不可用 (期望 command -v systemd-run 非空且 /run/systemd/system 存在, 实测 systemd-run='${run_bin}' /run/systemd/system=${state}); systemctl is-system-running='$(timeout 15 systemctl is-system-running 2>&1 | head -n 1)'"
        exit 1
    fi
    timeout 20 systemctl --version 2>/dev/null | head -n 1 >"${RS_OUT}.version" || true
    LOG_INFO "systemd: $(head -n 1 "${RS_OUT}.version" 2>/dev/null)"
}

# rs_run_unit <unit> <timeout_seconds> [Property=Value ...] -- <command> [args...]
#
# 属性一律走 --property=，命令以独立参数数组传给 systemd-run（不拼接成字符串，
# 避免 shell 二次解析）。--pipe + --wait 让单元输出直接回到调用方，并在单元
# 结束后返回；真正的退出码以 ExecMainStatus 为准（部分 systemd 版本下
# systemd-run 的返回码不传播 service 的 status）。
function rs_run_unit() {
    local unit=$1 tmo=$2
    local -a run_args=("--quiet" "--wait" "--pipe" "--unit=${unit}")
    shift 2
    while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do
        run_args+=("--property=$1")
        shift
    done
    if [ "$#" -gt 0 ] && [ "$1" = "--" ]; then
        shift
    fi

    RS_RC=""
    RS_STATUS=""
    : >"${RS_OUT}"
    timeout "${tmo}" systemd-run "${run_args[@]}" "$@" >"${RS_OUT}" 2>&1
    RS_RC=$?

    local exec_status=""
    exec_status=$(timeout 30 systemctl show -p ExecMainStatus --value "${unit}.service" 2>/dev/null | tr -d '[:space:]')
    case "${exec_status}" in
        '' | *[!0-9]*) RS_STATUS="unavailable" ;;
        *) RS_STATUS="${exec_status}" ;;
    esac
    LOG_INFO "unit=${unit}.service props='${run_args[*]}' cmd='$*' systemd-run_rc=${RS_RC} ExecMainStatus=${RS_STATUS} output=$(tr '\n' '|' <"${RS_OUT}" 2>/dev/null | head -c 400)"
}

# 命令的生效退出码：优先 ExecMainStatus（单元真的跑起来了），否则退回 systemd-run 的 rc。
function rs_effective_rc() {
    if [ "${RS_STATUS}" != "unavailable" ] && [ -n "${RS_STATUS}" ]; then
        printf '%s' "${RS_STATUS}"
    else
        printf '%s' "${RS_RC}"
    fi
}

function rs_unit_cleanup() {
    local unit=$1
    [ -n "${unit}" ] || return 0
    timeout 30 systemctl stop "${unit}.service" >/dev/null 2>&1 || LOG_WARN "post_test: systemctl stop ${unit}.service 未成功 (单元可能已自行结束)"
    timeout 30 systemctl reset-failed "${unit}.service" >/dev/null 2>&1 || LOG_WARN "post_test: systemctl reset-failed ${unit}.service 未成功"
    # 复核：单元必须已不在运行态，残留就再停一次并留日志（不能静默）。
    if timeout 30 systemctl is-active --quiet "${unit}.service" 2>/dev/null; then
        LOG_WARN "post_test: ${unit}.service 仍为 active, 再次 stop"
        timeout 30 systemctl stop "${unit}.service" >/dev/null 2>&1 || LOG_WARN "post_test: 二次 stop ${unit}.service 仍失败 (残留单元需人工处理)"
    fi
}
