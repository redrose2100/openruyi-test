#!/usr/bin/bash
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# #############################################
# @Desc : matrix init 用例：5 条启动路径 × 6 项检查的执行器。
#
# 不改默认 target、不切 rescue/emergency（那会掐断跑测通道）。路径检查读真实
# target 的定义与可达性（systemd-analyze verify / LoadState / CanStart /
# list-dependencies），行为检查用本用例专属临时 unit 图。pre 快照
# systemctl list-unit-files，post 删 unit、daemon-reload、reset-failed，再比对
# 过滤掉本用例 unit 后的清单；漂移只 LOG_ERROR，不改 run_test 结论。
# #############################################

INIT_NN=""
INIT_PATH=""
INIT_VERDICT="fail"
INIT_EVIDENCE=""
INIT_DIR=/etc/systemd/system
INIT_LOG=""
INIT_BEFORE=""

function init_unit() {
    printf 'ftim%s' "${INIT_NN}"
}

function init_write() {
    local name=$1
    shift
    printf '%s\n' "$@" >"${INIT_DIR}/${name}"
}

function init_prepare() {
    local nn=$1 path=$2 target service
    INIT_NN=${nn}
    INIT_PATH=${path}
    target="ftim${nn}.target"
    service="ftim${nn}.service"
    INIT_LOG="/tmp/ftim${nn}.order"
    INIT_BEFORE="/tmp/ftim${nn}.units.before"
    require_root
    require_cmd systemctl systemd-analyze journalctl
    systemctl list-unit-files >"${INIT_BEFORE}" 2>&1
    systemctl get-default >"/tmp/ftim${nn}.default.before" 2>&1
    rm -f "${INIT_LOG}"
    rm -f "${INIT_DIR}/ftim${nn}"*
    init_write "${service}" "[Unit]" "Description=matrix init fixture ${nn}" \
        "[Service]" "Type=oneshot" "RemainAfterExit=yes" \
        "ExecStart=/bin/sh -c 'echo service >> ${INIT_LOG}'"
    init_write "ftim${nn}dep.service" "[Unit]" "Description=matrix init dep ${nn}" \
        "[Service]" "Type=oneshot" "RemainAfterExit=yes" \
        "ExecStart=/bin/sh -c 'echo dep >> ${INIT_LOG}'"
    init_write "ftim${nn}main.service" "[Unit]" "Description=matrix init main ${nn}" \
        "Requires=ftim${nn}dep.service" "After=ftim${nn}dep.service" \
        "[Service]" "Type=oneshot" "RemainAfterExit=yes" \
        "ExecStart=/bin/sh -c 'echo main >> ${INIT_LOG}'"
    init_write "ftim${nn}fail.service" "[Unit]" "Description=matrix init fail ${nn}" \
        "[Service]" "Type=oneshot" "ExecStart=/bin/false"
    init_write "${target}" "[Unit]" "Description=matrix init target ${nn}" \
        "Wants=${service}" "After=${service}"
    init_write "ftim${nn}req.target" "[Unit]" "Description=matrix init require target ${nn}" \
        "Requires=ftim${nn}fail.service" "After=ftim${nn}fail.service"
    init_write "ftim${nn}want.target" "[Unit]" "Description=matrix init want target ${nn}" \
        "Wants=ftim${nn}fail.service" "After=ftim${nn}fail.service"
    if [ "${path}" = single_service ]; then
        systemctl enable "${service}" >/tmp/ftim${nn}.enable 2>&1 || {
            LOG_ERROR "init_prepare: systemctl enable ${service} failed: $(tr '\n' '|' </tmp/ftim${nn}.enable)"
            exit 1
        }
    fi
    systemctl daemon-reload >/dev/null 2>&1 || {
        LOG_ERROR "init_prepare: systemctl daemon-reload failed"
        exit 1
    }
    return 0
}

function init_restore() {
    local nn=${INIT_NN} rc=0 listing
    if [ -z "${nn}" ]; then
        return 0
    fi
    systemctl stop "ftim${nn}.target" "ftim${nn}main.service" "ftim${nn}dep.service" \
        "ftim${nn}.service" "ftim${nn}req.target" "ftim${nn}want.target" >/dev/null 2>&1
    systemctl disable "ftim${nn}.service" >/dev/null 2>&1
    rm -f "${INIT_DIR}/ftim${nn}"* || rc=1
    systemctl daemon-reload >/dev/null 2>&1 || rc=1
    systemctl reset-failed >/dev/null 2>&1
    if [ -f "${INIT_BEFORE}" ]; then
        systemctl list-unit-files >/tmp/ftim${nn}.units.after 2>&1
        listing=$(grep -v "ftim${nn}" /tmp/ftim${nn}.units.after)
        if [ "${listing}" != "$(cat "${INIT_BEFORE}")" ]; then
            LOG_ERROR "init_restore: unit-file listing changed beyond this case: $(diff -u "${INIT_BEFORE}" /tmp/ftim${nn}.units.after | head -n 20 | tr '\n' '|')"
            rc=1
        fi
        rm -f /tmp/ftim${nn}.units.after
    fi
    rm -f /tmp/ftim${nn}.units.before /tmp/ftim${nn}.default.before /tmp/ftim${nn}.enable \
        /tmp/ftim${nn}.journal.err /tmp/ftim${nn}.op "${INIT_LOG}"
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "init_restore: cleanup incomplete (run_test verdict is unchanged)"
    fi
    INIT_NN=""
    return 0
}

function init_real_target() {
    case "${INIT_PATH}" in
    multi_user) printf '%s' multi-user.target ;;
    rescue) printf '%s' rescue.target ;;
    emergency) printf '%s' emergency.target ;;
    single_service) printf 'ftim%s.service' "${INIT_NN}" ;;
    dependency) printf 'ftim%smain.service' "${INIT_NN}" ;;
    *) printf '' ;;
    esac
}

# init_case <check>：结论写 INIT_VERDICT / INIT_EVIDENCE，证据含原始 rc 与 show 输出。
function init_case() {
    local check=$1 nn=${INIT_NN} target="ftim${INIT_NN}.target"
    local real rc state load enabled verify_rc before after deps log before_id after_id lines
    INIT_VERDICT=fail
    INIT_EVIDENCE=""
    real=$(init_real_target)

    case "${check}" in
    target_reached)
        state=$(systemctl is-active multi-user.target 2>&1)
        load=$(systemctl is-active "${target}" 2>&1)
        systemctl start "${target}" >/tmp/ftim${nn}.op 2>&1
        rc=$?
        load=$(systemctl is-active "${target}" 2>&1)
        deps_target=${real}
        [ "${INIT_PATH}" = single_service ] && deps_target=${target}
        deps=$(systemctl list-dependencies --no-pager "${deps_target}" 2>&1 | wc -l)
        if [ "${INIT_PATH}" = rescue ] || [ "${INIT_PATH}" = emergency ]; then
            systemd-analyze verify "${real}" >/tmp/ftim${nn}.verify 2>&1
            verify_rc=$?
        else
            verify_rc=0
        fi
        if [ "${INIT_PATH}" = single_service ]; then
            enabled=$(systemctl is-enabled "ftim${nn}.service" 2>&1)
        else
            enabled=-
        fi
        INIT_EVIDENCE="start_rc=${rc} fixture_state='${load}' real='${real}' real_state='${state}' verify_rc=${verify_rc} deps_target='${deps_target}' deps_lines=${deps} enabled='${enabled}' op='$(tr '\n' '|' </tmp/ftim${nn}.op)'"
        if [ "${rc}" -eq 0 ] && [ "${load}" = active ] && [ "${deps}" -gt 1 ] && [ "${verify_rc}" -eq 0 ]; then
            if [ "${INIT_PATH}" = multi_user ] && [ "${state}" != active ]; then
                :
            elif [ "${INIT_PATH}" = single_service ] && [ "${enabled}" != enabled ]; then
                :
            else
                INIT_VERDICT=ok
            fi
        fi
        ;;
    unit_state)
        systemctl start "${target}" >/dev/null 2>&1
        state=$(systemctl show -p LoadState -p ActiveState -p UnitFileState "${target}" 2>&1 | tr '\n' '|')
        load=$(systemctl show -p LoadState --value "${real}" 2>&1)
        INIT_EVIDENCE="fixture='${state}' real='${real}' real_load='${load}'"
        if printf '%s' "${state}" | grep -q 'LoadState=loaded' &&
            printf '%s' "${state}" | grep -q 'ActiveState=active' &&
            [ "${load}" = loaded ]; then
            INIT_VERDICT=ok
        fi
        ;;
    dependency_order)
        rm -f "${INIT_LOG}"
        systemctl start "ftim${nn}main.service" >/tmp/ftim${nn}.op 2>&1
        rc=$?
        log=$(tr '\n' '|' <"${INIT_LOG}" 2>/dev/null)
        deps=$(systemctl show -p After --value "ftim${nn}main.service" 2>&1)
        INIT_EVIDENCE="start_rc=${rc} order_log='${log}' after='${deps}' real='${real}' op='$(tr '\n' '|' </tmp/ftim${nn}.op)'"
        if [ "${rc}" -eq 0 ] && printf '%s' "${deps}" | grep -qF "ftim${nn}dep.service" &&
            [ "$(head -n 1 "${INIT_LOG}" 2>/dev/null)" = dep ]; then
            INIT_VERDICT=ok
        fi
        ;;
    failure_propagation)
        systemctl start "ftim${nn}req.target" >/tmp/ftim${nn}.req 2>&1
        rc=$?
        state=$(systemctl is-failed "ftim${nn}fail.service" 2>&1)
        systemctl start "ftim${nn}want.target" >/tmp/ftim${nn}.want 2>&1
        local want_rc=$?
        after=$(systemctl is-active "ftim${nn}want.target" 2>&1)
        INIT_EVIDENCE="requires_rc=${rc} requires_error='$(tr '\n' '|' </tmp/ftim${nn}.req)' failed_unit='${state}' wants_rc=${want_rc} wants_state='${after}' wants_error='$(tr '\n' '|' </tmp/ftim${nn}.want)'"
        if [ "${rc}" -ne 0 ] && [ "${state}" = failed ] && [ "${want_rc}" -eq 0 ] && [ "${after}" = active ]; then
            INIT_VERDICT=ok
        fi
        ;;
    boot_log_clean)
        # 正对照：先证明 journalctl 可读，且对本用例 unit 真能取到日志行，
        # 否则“0 行 error”可能只是 journalctl 自己失败造成的恒真。
        systemctl start "${target}" >/tmp/ftim${nn}.op 2>&1
        local start_rc=$?
        journalctl --no-pager -n 1 -q >/dev/null 2>/tmp/ftim${nn}.journal.err
        local journal_rc=$?
        local unit_out unit_rc
        unit_out=$(journalctl -b --no-pager -q -u "ftim${nn}.service" -u "${target}" 2>>/tmp/ftim${nn}.journal.err)
        unit_rc=$?
        local unit_lines
        unit_lines=$(printf '%s' "${unit_out}" | grep -c . || true)
        local err_out err_rc lines
        err_out=$(journalctl -b --no-pager -q -p err -u "ftim${nn}.service" -u "${target}" 2>>/tmp/ftim${nn}.journal.err)
        err_rc=$?
        lines=$(printf '%s' "${err_out}" | grep -c . || true)
        sysstate=$(systemctl is-system-running 2>&1)
        INIT_EVIDENCE="start_rc=${start_rc} journal_rc=${journal_rc} unit_rc=${unit_rc} unit_lines=${unit_lines} err_rc=${err_rc} error_lines=${lines} system_state='${sysstate}' journal_err='$(tr '\n' '|' </tmp/ftim${nn}.journal.err)' unit_tail='$(printf '%s' "${unit_out}" | tail -n 3 | tr '\n' '|')' err_tail='$(printf '%s' "${err_out}" | tail -n 5 | tr '\n' '|')' op='$(tr '\n' '|' </tmp/ftim${nn}.op)'"
        if [ "${start_rc}" -eq 0 ] && [ "${journal_rc}" -eq 0 ] && [ "${unit_rc}" -eq 0 ] &&
            [ "${unit_lines}" -gt 0 ] && [ "${err_rc}" -eq 0 ] && [ "${lines}" -eq 0 ]; then
            INIT_VERDICT=ok
        fi
        ;;
    restart_consistency)
        systemctl start "${target}" >/dev/null 2>&1
        before=$(systemctl show -p ActiveState -p InvocationID "ftim${nn}.service" 2>&1 | tr '\n' '|')
        before_id=$(systemctl show -p InvocationID --value "ftim${nn}.service" 2>&1)
        systemctl restart "ftim${nn}.service" >/tmp/ftim${nn}.op 2>&1
        rc=$?
        after=$(systemctl show -p ActiveState -p InvocationID "ftim${nn}.service" 2>&1 | tr '\n' '|')
        after_id=$(systemctl show -p InvocationID --value "ftim${nn}.service" 2>&1)
        enabled=$(systemctl is-enabled "ftim${nn}.service" 2>&1)
        INIT_EVIDENCE="restart_rc=${rc} before='${before}' after='${after}' enabled='${enabled}' op='$(tr '\n' '|' </tmp/ftim${nn}.op)'"
        if [ "${rc}" -eq 0 ] && [ -n "${before_id}" ] && [ -n "${after_id}" ] &&
            [ "${before_id}" != "${after_id}" ] &&
            printf '%s' "${after}" | grep -q 'ActiveState=active'; then
            INIT_VERDICT=ok
        fi
        ;;
    *)
        INIT_EVIDENCE="unknown check='${check}'"
        ;;
    esac
    return 0
}
