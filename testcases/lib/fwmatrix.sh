#!/usr/bin/bash
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# #############################################
# @Desc : matrix firewall 用例：4 个表/链 × 8 个动作的执行器。
#
# 所有规则只写在专用 netns 里（ip netns exec），不碰宿主规则；pre 仍按约束对
# 宿主 iptables-save 做快照，post 逐字节比对，漂移则 iptables-restore 还原并
# LOG_ERROR（不改变 run_test 的结论，post 恒返回 0）。
#
# 用例只做两件事：
#   pre_test:  fw_prepare <nn>
#   run_test:  fw_case <target> <action>; assert_eq "verdict=${FW_VERDICT} evidence='${FW_EVIDENCE}'" "verdict=ok" ...
#   post_test: fw_restore
# #############################################

FW_PORT=0
FW_PORT2=0
FW_PORT3=0
FW_COMMENT=""
FW_VERDICT="fail"
FW_EVIDENCE=""
FW_PIDS=()
FW_BEFORE=""
HOST_SNAPSHOT=""
FW_NS_SNAPSHOT=""

function fw_try() {
    local port=$1 payload=$2 output rc
    # filter INPUT 必须由 netns 外的客户端打进去，否则测不到 INPUT 链；
    # 其余表/链的被测路径都在 netns 内部（OUTPUT / nat OUTPUT）。
    if [ "${FW_TARGET}" = filter_input ]; then
        output=$(timeout 5 python3 "${NETSOCK}" tcp-client "${NS_IP}" "${port}" "${payload}" 2>&1)
    else
        output=$(ip netns exec "${NS}" timeout 5 python3 "${NETSOCK}" tcp-client \
            "${NS_IP}" "${port}" "${payload}" 2>&1)
    fi
    rc=$?
    FW_PROBE="rc=${rc} $(printf '%s' "${output}" | tr '\n' '|')"
    if printf '%s' "${output}" | grep -q "reply=ACK:${payload}"; then
        FW_PROBE_OK=yes
    else
        FW_PROBE_OK=no
    fi
    return 0
}

function fw_start_servers() {
    local port
    for port in "${FW_PORT}" "${FW_PORT2}"; do
        ip netns exec "${NS}" python3 "${NETSOCK}" tcp-server "${NS_IP}" "${port}" \
            "/tmp/ftmatrix_fw_${port}.ready" >"/tmp/ftmatrix_fw_${port}.log" 2>&1 &
        FW_PIDS+=("$!")
    done
    for port in "${FW_PORT}" "${FW_PORT2}"; do
        for _try in $(seq 1 100); do
            [ -f "/tmp/ftmatrix_fw_${port}.ready" ] && break
            sleep 0.1
        done
    done
    return 0
}

function fw_stop_servers() {
    local pid
    for pid in "${FW_PIDS[@]}"; do
        kill "${pid}" >/dev/null 2>&1
        wait "${pid}" 2>/dev/null
    done
    FW_PIDS=()
    return 0
}

# fw_prepare <nn> <target>：target 决定端口分配与规则语义。
function fw_prepare() {
    local nn=$1 target=$2
    FW_PORT=$((18200 + 10#${nn}))
    FW_PORT2=$((FW_PORT + 100))
    FW_PORT3=$((FW_PORT + 200))
    FW_COMMENT="fwmx${nn}"
    HOST_SNAPSHOT="/tmp/ftmatrix_fw_${nn}.host.before"
    require_root
    if ! command -v iptables >/dev/null 2>&1; then
        DNF_INSTALL iptables >/tmp/ftmatrix_fw_${nn}.install.log 2>&1 || {
            LOG_ERROR "Precondition failed: iptables is not installable: $(tail -n 3 /tmp/ftmatrix_fw_${nn}.install.log | tr '\n' '|')"
            exit 1
        }
    fi
    require_cmd ip python3 iptables iptables-save iptables-restore
    iptables-save >"${HOST_SNAPSHOT}" 2>/tmp/ftmatrix_fw_${nn}.save.err || {
        LOG_ERROR "Precondition failed: iptables-save failed: $(tr '\n' '|' </tmp/ftmatrix_fw_${nn}.save.err)"
        exit 1
    }
    systemctl list-unit-files >"/tmp/ftmatrix_fw_${nn}.units.before" 2>&1
    netns_up "ftfw${nn}" "ftfwh${nn}" "ftfwn${nn}" || exit 1
    # netns 内的基线规则也要在 post 里逐项还原：先存一份，清理时按它恢复。
    FW_NS_SNAPSHOT="/tmp/ftmatrix_fw_${nn}.ns.before"
    ip netns exec "${NS}" iptables-save >"${FW_NS_SNAPSHOT}" 2>&1
    FW_TARGET=${target}
    fw_start_servers
    return 0
}

function fw_restore() {
    local rc=0 drift
    fw_stop_servers
    if [ -n "${NS}" ] && [ -n "${FW_NS_SNAPSHOT}" ] && [ -s "${FW_NS_SNAPSHOT}" ]; then
        ip netns exec "${NS}" iptables-restore <"${FW_NS_SNAPSHOT}" >/dev/null 2>&1 || rc=1
    fi
    netns_down
    if [ -n "${HOST_SNAPSHOT}" ] && [ -f "${HOST_SNAPSHOT}" ]; then
        iptables-save >/tmp/ftmatrix_fw.after 2>/dev/null
        if ! diff -q "${HOST_SNAPSHOT}" /tmp/ftmatrix_fw.after >/dev/null 2>&1; then
            LOG_ERROR "fw_restore: host iptables ruleset drifted: $(diff -u "${HOST_SNAPSHOT}" /tmp/ftmatrix_fw.after | head -n 20 | tr '\n' '|')"
            iptables-restore <"${HOST_SNAPSHOT}" >/dev/null 2>&1 || rc=1
            iptables-save >/tmp/ftmatrix_fw.after2 2>/dev/null
            if ! diff -q "${HOST_SNAPSHOT}" /tmp/ftmatrix_fw.after2 >/dev/null 2>&1; then
                LOG_ERROR "fw_restore: host iptables ruleset STILL differs after restore: $(diff -u "${HOST_SNAPSHOT}" /tmp/ftmatrix_fw.after2 | head -n 20 | tr '\n' '|')"
            fi
        fi
        rm -f /tmp/ftmatrix_fw.after /tmp/ftmatrix_fw.after2
    fi
    rm -f /tmp/ftmatrix_fw_*.ready /tmp/ftmatrix_fw_*.log /tmp/ftmatrix_fw_*.ns.before \
        /tmp/ftmatrix_fw_*.units.before /tmp/ftmatrix_fw_*.host.before \
        /tmp/ftmatrix_fw_*.save.err /tmp/ftmatrix_fw_*.install.log \
        /tmp/ftmatrix_fw.op /tmp/ftmatrix_fw.rules
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "fw_restore: some restore steps failed (run_test verdict is unchanged)"
    fi
    return 0
}

function fw_chain_args() {
    case "${FW_TARGET}" in
    filter_input) FW_TABLE=filter; FW_CHAIN=INPUT ;;
    filter_output) FW_TABLE=filter; FW_CHAIN=OUTPUT ;;
    mangle) FW_TABLE=mangle; FW_CHAIN=OUTPUT ;;
    nat) FW_TABLE=nat; FW_CHAIN=OUTPUT ;;
    *) LOG_ERROR "fw_chain_args: unknown target '${FW_TARGET}'"; return 1 ;;
    esac
    return 0
}

# 过滤/抓包规则（filter、mangle）：DROP 目标端口。
function fw_drop_rule() {
    printf '%s' "-p tcp --dport ${FW_PORT} -m comment --comment ${FW_COMMENT} -j DROP"
}

# nat 规则：把目标端口 DNAT 到 FW_PORT2。
function fw_nat_rule() {
    local to_port=${1-${FW_PORT2}}
    printf '%s' "-p tcp --dport ${FW_PORT} -m comment --comment ${FW_COMMENT} -j DNAT --to-destination ${NS_IP}:${to_port}"
}

function fw_is_nat() {
    [ "${FW_TARGET}" = nat ]
}

# 基线：filter/mangle 关闭规则后端口可达；nat 未加 DNAT 时端口不可达。
function fw_probe() {
    fw_try "${FW_PORT}" "probe${FW_COMMENT}"
    FW_LAST=${FW_PROBE_OK}
}

function fw_rule_count() {
    ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -S "${FW_CHAIN}" 2>/dev/null |
        grep -cF -- "${FW_COMMENT}" || true
}

function fw_rule_pkts() {
    ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -L "${FW_CHAIN}" -v -x -n 2>/dev/null |
        awk -v mark="${FW_COMMENT}" '$0 ~ mark {for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+$/) {print $i; exit}}'
}

# fw_case <action>：执行动作并把结论写进 FW_VERDICT / FW_EVIDENCE。
# 失败证据里必须同时有 rc、iptables 规则原文和探针原文。
function fw_case() {
    local action=$1 rule first before after list count pkts rc err policy_line
    FW_VERDICT=fail
    FW_EVIDENCE=""
    if ! fw_chain_args; then
        FW_EVIDENCE="target=${FW_TARGET} chain=unknown"
        return 0
    fi
    if fw_is_nat; then
        rule=$(fw_nat_rule)
    else
        rule=$(fw_drop_rule)
    fi

    case "${action}" in
    add)
        fw_probe
        before=${FW_LAST}
        ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -A "${FW_CHAIN}" ${rule} \
            >/tmp/ftmatrix_fw.op 2>&1
        rc=$?
        fw_probe
        after=${FW_LAST}
        count=$(fw_rule_count)
        FW_EVIDENCE="rc=${rc} rule='-A ${FW_CHAIN} ${rule}' before_ok=${before} after_ok=${after} count=${count} probe='${FW_PROBE}' op='$(tr '\n' '|' </tmp/ftmatrix_fw.op)'"
        if [ "${rc}" -eq 0 ] && [ "${count}" -ge 1 ]; then
            if fw_is_nat; then
                [ "${before}" = no ] && [ "${after}" = yes ] && FW_VERDICT=ok
            else
                [ "${before}" = yes ] && [ "${after}" = no ] && FW_VERDICT=ok
            fi
        fi
        ;;
    delete)
        ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -A "${FW_CHAIN}" ${rule} >/dev/null 2>&1
        fw_probe
        before=${FW_LAST}
        ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -D "${FW_CHAIN}" ${rule} \
            >/tmp/ftmatrix_fw.op 2>&1
        rc=$?
        fw_probe
        after=${FW_LAST}
        count=$(fw_rule_count)
        FW_EVIDENCE="rc=${rc} deleted='${rule}' before_ok=${before} after_ok=${after} count=${count} probe='${FW_PROBE}' op='$(tr '\n' '|' </tmp/ftmatrix_fw.op)'"
        if [ "${rc}" -eq 0 ] && [ "${count}" -eq 0 ]; then
            if fw_is_nat; then
                [ "${before}" = yes ] && [ "${after}" = no ] && FW_VERDICT=ok
            else
                [ "${before}" = no ] && [ "${after}" = yes ] && FW_VERDICT=ok
            fi
        fi
        ;;
    insert)
        ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -A "${FW_CHAIN}" \
            -p tcp --dport "${FW_PORT}" -m comment --comment "${FW_COMMENT}base" -j ACCEPT >/dev/null 2>&1
        ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -I "${FW_CHAIN}" 1 ${rule} \
            >/tmp/ftmatrix_fw.op 2>&1
        rc=$?
        first=$(ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -S "${FW_CHAIN}" 2>/dev/null | head -n 1)
        fw_probe
        after=${FW_LAST}
        FW_EVIDENCE="rc=${rc} first_rule='${first}' after_ok=${after} probe='${FW_PROBE}' op='$(tr '\n' '|' </tmp/ftmatrix_fw.op)'"
        if [ "${rc}" -eq 0 ] && printf '%s' "${first}" | grep -qF -- "${FW_COMMENT}"; then
            if fw_is_nat; then
                [ "${after}" = yes ] && FW_VERDICT=ok
            else
                [ "${after}" = no ] && FW_VERDICT=ok
            fi
        fi
        ;;
    replace)
        if fw_is_nat; then
            ip netns exec "${NS}" iptables -w -t nat -A OUTPUT $(fw_nat_rule "${FW_PORT2}") >/dev/null 2>&1
            fw_probe
            before=${FW_LAST}
            ip netns exec "${NS}" iptables -w -t nat -R OUTPUT 1 $(fw_nat_rule "${FW_PORT3}") \
                >/tmp/ftmatrix_fw.op 2>&1
            rc=$?
            fw_probe
            after=${FW_LAST}
            FW_EVIDENCE="rc=${rc} before_ok=${before} after_ok=${after} to_port3=${FW_PORT3} probe='${FW_PROBE}' op='$(tr '\n' '|' </tmp/ftmatrix_fw.op)'"
            [ "${rc}" -eq 0 ] && [ "${before}" = yes ] && [ "${after}" = no ] && FW_VERDICT=ok
        else
            ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -A "${FW_CHAIN}" $(fw_drop_rule) >/dev/null 2>&1
            fw_probe
            before=${FW_LAST}
            ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -R "${FW_CHAIN}" 1 \
                -p tcp --dport "${FW_PORT}" -m comment --comment "${FW_COMMENT}" -j ACCEPT \
                >/tmp/ftmatrix_fw.op 2>&1
            rc=$?
            fw_probe
            after=${FW_LAST}
            FW_EVIDENCE="rc=${rc} before_ok=${before} after_ok=${after} probe='${FW_PROBE}' op='$(tr '\n' '|' </tmp/ftmatrix_fw.op)'"
            [ "${rc}" -eq 0 ] && [ "${before}" = no ] && [ "${after}" = yes ] && FW_VERDICT=ok
        fi
        ;;
    flush)
        ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -A "${FW_CHAIN}" ${rule} >/dev/null 2>&1
        ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -A "${FW_CHAIN}" \
            -p tcp --dport "$((FW_PORT + 1))" -m comment --comment "${FW_COMMENT}b" -j ACCEPT >/dev/null 2>&1
        fw_probe
        before=${FW_LAST}
        ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -F "${FW_CHAIN}" \
            >/tmp/ftmatrix_fw.op 2>&1
        rc=$?
        fw_probe
        after=${FW_LAST}
        count=$(fw_rule_count)
        list=$(ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -S "${FW_CHAIN}" 2>/dev/null | tr '\n' '|')
        FW_EVIDENCE="rc=${rc} before_ok=${before} after_ok=${after} count=${count} rules='${list}' probe='${FW_PROBE}' op='$(tr '\n' '|' </tmp/ftmatrix_fw.op)'"
        if [ "${rc}" -eq 0 ] && [ "${count}" -eq 0 ]; then
            if fw_is_nat; then
                [ "${before}" = yes ] && [ "${after}" = no ] && FW_VERDICT=ok
            else
                [ "${before}" = no ] && [ "${after}" = yes ] && FW_VERDICT=ok
            fi
        fi
        ;;
    policy)
        if fw_is_nat; then
            ip netns exec "${NS}" iptables -w -t nat -A OUTPUT $(fw_nat_rule) >/dev/null 2>&1
            fw_probe
            before=${FW_LAST}
            err=$(ip netns exec "${NS}" iptables -w -t nat -P OUTPUT DROP 2>&1)
            rc=$?
            policy_line=$(ip netns exec "${NS}" iptables -w -t nat -S OUTPUT 2>/dev/null | head -n 1)
            ip netns exec "${NS}" iptables -w -t nat -P OUTPUT ACCEPT >/dev/null 2>&1
            FW_EVIDENCE="rc=${rc} err='${err}' policy_line='${policy_line}' nat_rule_ok=${before} probe='${FW_PROBE}'"
            if [ "${rc}" -ne 0 ] && [ -n "${err}" ]; then
                FW_VERDICT=ok
            elif [ "${rc}" -eq 0 ] && printf '%s' "${policy_line}" | grep -q 'DROP'; then
                FW_VERDICT=ok
            fi
        else
            policy_line=$(ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -S "${FW_CHAIN}" 2>/dev/null | head -n 1)
            fw_probe
            before=${FW_LAST}
            ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -P "${FW_CHAIN}" DROP \
                >/tmp/ftmatrix_fw.op 2>&1
            rc=$?
            fw_probe
            dropped=${FW_LAST}
            dropped_probe=${FW_PROBE}
            ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -P "${FW_CHAIN}" ACCEPT >/dev/null 2>&1
            fw_probe
            after=${FW_LAST}
            FW_EVIDENCE="rc=${rc} original='${policy_line}' before_ok=${before} drop_policy_ok=${dropped} after_ok=${after} drop_probe='${dropped_probe}' probe='${FW_PROBE}' op='$(tr '\n' '|' </tmp/ftmatrix_fw.op)'"
            [ "${rc}" -eq 0 ] && [ "${before}" = yes ] && [ "${dropped}" = no ] && [ "${after}" = yes ] && FW_VERDICT=ok
        fi
        ;;
    persist)
        ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -A "${FW_CHAIN}" ${rule} >/dev/null 2>&1
        ip netns exec "${NS}" iptables-save -t "${FW_TABLE}" >/tmp/ftmatrix_fw.rules 2>&1
        rc=$?
        ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -F "${FW_CHAIN}" >/dev/null 2>&1
        fw_probe
        flushed=${FW_LAST}
        ip netns exec "${NS}" iptables-restore </tmp/ftmatrix_fw.rules >/tmp/ftmatrix_fw.op 2>&1
        restore_rc=$?
        count=$(fw_rule_count)
        fw_probe
        after=${FW_LAST}
        FW_EVIDENCE="save_rc=${rc} restore_rc=${restore_rc} flushed_ok=${flushed} restored_ok=${after} count=${count} saved='$(tr '\n' '|' </tmp/ftmatrix_fw.rules | head -c 200)' probe='${FW_PROBE}' op='$(tr '\n' '|' </tmp/ftmatrix_fw.op)'"
        if [ "${rc}" -eq 0 ] && [ "${restore_rc}" -eq 0 ] && [ "${count}" -ge 1 ]; then
            if fw_is_nat; then
                [ "${flushed}" = no ] && [ "${after}" = yes ] && FW_VERDICT=ok
            else
                [ "${flushed}" = yes ] && [ "${after}" = no ] && FW_VERDICT=ok
            fi
        fi
        ;;
    counter)
        ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -A "${FW_CHAIN}" ${rule} >/dev/null 2>&1
        fw_probe
        fw_probe
        pkts=$(fw_rule_pkts)
        before=${FW_LAST}
        line=$(ip netns exec "${NS}" iptables -w -t "${FW_TABLE}" -L "${FW_CHAIN}" -v -x -n 2>/dev/null | grep -F -- "${FW_COMMENT}" | tr '\n' '|')
        FW_EVIDENCE="pkts='${pkts}' probe_ok=${before} counter_line='${line}' probe='${FW_PROBE}'"
        if [ -n "${pkts}" ] && [ "${pkts}" -ge 2 ]; then
            if fw_is_nat; then
                [ "${before}" = yes ] && FW_VERDICT=ok
            else
                [ "${before}" = no ] && FW_VERDICT=ok
            fi
        fi
        ;;
    *)
        FW_EVIDENCE="unknown action='${action}'"
        ;;
    esac
    return 0
}
