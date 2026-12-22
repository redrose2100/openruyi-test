#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   Security test: audit rules are loaded in the kernel and really produce audit records, not only present in rules.d
# @TC        :   TC-SEC-AI-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_audit_integrity_01_rules_produce_events"
PROBE_TARGET="${TEST_DIR}/probe_target"
AUDIT_KEY="sec_audit_integrity_probe"
PRIOR_STATE_FILE="${TEST_DIR}/auditd.prior"

# 本用例要证明的是"规则真的在产生审计记录"，不是"auditd 起来了"——
# 后者已由 openruyi-test issue #14 跟踪（auditd 未启动，33 例 31 失败），
# 这里不重复报同一现象，只在 auditd 起不来时判红并在 message 里引用 #14 便于归因。
#
# 两个断言：
#   1) `auditctl -l` ≥ 1 条：规则被内核加载。配置文件里有规则但内核里没有，
#      等于审计不生效（rules.d 存在 ≠ 生效）。
#   2) 现场挂一条探针 watch 规则并触发它，用 `ausearch -m SYSCALL -ts <本次运行
#      开始时刻>` 取回记录：证明从"规则→内核→审计记录→ausearch 可检索"这条链
#      是通的。时间窗取本次运行开始时刻而不是笼统的 "recent"，避免捡到上一轮
#      同 key 的旧记录造成假绿。
# 探针规则在 post_test 删除，auditd 服务恢复成 pre_test 之前的状态。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'audit probe target\n' >"${PROBE_TARGET}"

    # auditctl / ausearch 由 audit 包提供；缺了就装，装不上判红。
    if ! command -v auditctl >/dev/null 2>&1 || ! command -v ausearch >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "audit") || install_rc=$?
        if [ "${install_rc}" -ne 0 ]; then
            LOG_ERROR "前置校验失败: DNF_INSTALL audit 未成功 (期望 dnf -y install audit 成功, 实测 rc=${install_rc}), auditctl/ausearch 不可用"
            exit 1
        fi
    fi

    local tool missing_tool=""
    for tool in auditctl ausearch systemctl; do
        command -v "${tool}" >/dev/null 2>&1 || { missing_tool="${tool}"; break; }
    done
    if [ -n "${missing_tool}" ]; then
        LOG_ERROR "前置校验失败: ${missing_tool} 缺失, 无法判定审计规则与审计记录 (期望 command -v ${missing_tool} 有输出, 实测为空; audit 已尝试安装)"
        exit 1
    fi

    # 先记录开始前的服务状态，post_test 按它恢复（原本没起就停回去）。
    prior_active=$(systemctl is-active auditd 2>/dev/null)
    printf '%s\n' "${prior_active:-unknown}" >"${PRIOR_STATE_FILE}"
    systemctl start auditd >"${TEST_DIR}/auditd-start.out" 2>"${TEST_DIR}/auditd-start.err"
    start_rc=$?
    # auditd 起来要一点时间，is-active 立刻取可能还是 activating；等最多 10s。
    attempt=1
    while [ "${attempt}" -le 10 ]; do
        auditd_active=$(systemctl is-active auditd 2>/dev/null)
        [ "${auditd_active}" = "active" ] && break
        sleep 1
        attempt=$((attempt + 1))
    done
    # 成功与否都要打这一行：只看到失败日志时也要能立刻判断服务状态。
    LOG_INFO "auditd_active=${auditd_active} (启动前=${prior_active:-unknown}, systemctl start rc=${start_rc}, 等待 ${attempt} 次)"
    if [ "${auditd_active}" != "active" ]; then
        LOG_ERROR "前置缺失: auditd 未能启动 (期望 systemctl start auditd 后 is-active 为 active, 实测 '${auditd_active}', rc=${start_rc}), stderr='$(tr '\n' ' ' <"${TEST_DIR}/auditd-start.err" | head -c 300)'; 归因见 openruyi-test issue #14 (auditd 未启动, 审计规则未生效)"
        exit 1
    fi

    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 30 auditctl -l >"${TEST_DIR}/rules.loaded" 2>"${TEST_DIR}/rules.err"
    list_rc=$?
    if [ "${list_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: auditctl -l 应成功列出内核已加载规则 (期望 rc=0, 实测 rc=${list_rc}): $(tr '\n' ' ' <"${TEST_DIR}/rules.err" | head -c 300)"
        exit 1
    fi
    loaded_before=$(wc -l <"${TEST_DIR}/rules.loaded")
    LOG_INFO "auditctl -l 已加载规则 ${loaded_before} 条 (auditd_active=$(systemctl is-active auditd))"$'\n'"$(head -n 20 "${TEST_DIR}/rules.loaded")"
    test "${loaded_before}" -ge 1
    loaded_rc=$?
    CHECK_RESULT "${loaded_rc}" 0 0 "object=内核已加载的审计规则 expected 至少 1 条 (auditctl -l) actual ${loaded_before} 条; 规则文件存在但未加载同样是审计不生效, 归因见 issue #14"

    # 现场挂探针规则：watch 自己创建的文件，读一次必然产生一条事件，
    # 不依赖镜像自带规则里恰好有可触发的对象。
    started_at=$(date '+%m/%d/%Y %H:%M:%S')
    timeout 30 auditctl -w "${PROBE_TARGET}" -p r -k "${AUDIT_KEY}" >"${TEST_DIR}/ruleadd.out" 2>"${TEST_DIR}/ruleadd.err"
    add_rc=$?
    if [ "${add_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: auditctl -w ${PROBE_TARGET} -p r -k ${AUDIT_KEY} 应成功挂载探针规则 (期望 rc=0, 实测 rc=${add_rc}): $(tr '\n' ' ' <"${TEST_DIR}/ruleadd.err" | head -c 300)"
        exit 1
    fi
    LOG_INFO "已挂载探针规则: $(tr '\n' ' ' <"${TEST_DIR}/ruleadd.out")"

    # 触发探针：读被 watch 的文件（root 读也会记 PATH/SYSCALL）。
    event_count=0
    search_rc=0
    attempt=1
    while [ "${attempt}" -le 10 ]; do
        timeout 10 cat "${PROBE_TARGET}" >/dev/null 2>&1
        timeout 30 ausearch -m SYSCALL -ts "${started_at}" -k "${AUDIT_KEY}" >"${TEST_DIR}/ausearch.out" 2>"${TEST_DIR}/ausearch.err"
        search_rc=$?
        event_count=$(awk '/type=SYSCALL/ { n++ } END { print n + 0 }' "${TEST_DIR}/ausearch.out")
        [ "${event_count}" -ge 1 ] && break
        attempt=$((attempt + 1))
        sleep 1
    done
    if [ "${event_count}" -eq 0 ]; then
        # 部分 ausearch 版本对 -m 与 -k 的组合行为不同：退回只按 key 过滤，
        # 再在结果里数 SYSCALL 记录。判据不变（事件里必须有 SYSCALL 记录）。
        timeout 30 ausearch -ts "${started_at}" -k "${AUDIT_KEY}" >"${TEST_DIR}/ausearch-keys.out" 2>"${TEST_DIR}/ausearch-keys.err"
        keys_rc=$?
        event_count=$(awk '/type=SYSCALL/ { n++ } END { print n + 0 }' "${TEST_DIR}/ausearch-keys.out")
        LOG_INFO "ausearch -m SYSCALL -k 未命中, 退回 -k 过滤后取 type=SYSCALL: ${event_count} 条 (rc=${keys_rc})"
    fi
    LOG_INFO "探针 key=${AUDIT_KEY} 自 ${started_at} 起 type=SYSCALL 记录 ${event_count} 条 (ausearch rc=${search_rc})"$'\n'"$(grep -m 3 'type=SYSCALL' "${TEST_DIR}/ausearch.out" "${TEST_DIR}/ausearch-keys.out" 2>/dev/null | head -c 800)"
    test "${event_count}" -ge 1
    events_rc=$?
    CHECK_RESULT "${events_rc}" 0 0 "object=审计规则的实际产出 expected ausearch 在本次运行开始时刻之后能取到 key=${AUDIT_KEY} 的 type=SYSCALL 记录 (>=1 条) actual ${event_count} 条 (ausearch rc=${search_rc}), stderr='$(tr '\n' ' ' <"${TEST_DIR}/ausearch.err" | head -c 300)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."

    if command -v auditctl >/dev/null 2>&1; then
        timeout 30 auditctl -W -w "${PROBE_TARGET}" -p r -k "${AUDIT_KEY}" >"${TEST_DIR}/ruledel.out" 2>"${TEST_DIR}/ruledel.err"
        del_rc=$?
        if [ "${del_rc}" -ne 0 ]; then
            LOG_WARN "删除探针规则失败 (rc=${del_rc}), 请手工执行 'auditctl -W -w ${PROBE_TARGET} -p r -k ${AUDIT_KEY}': $(tr '\n' ' ' <"${TEST_DIR}/ruledel.err" | head -c 300)"
        else
            remaining=$(auditctl -l 2>/dev/null | grep -c -F -- "${AUDIT_KEY}")
            LOG_INFO "探针规则已删除, 剩余引用 ${remaining} 条"
        fi
    fi

    prior_active=$(cat "${PRIOR_STATE_FILE}" 2>/dev/null)
    if [ -n "${prior_active}" ] && [ "${prior_active}" != "active" ]; then
        systemctl stop auditd >"${TEST_DIR}/auditd-stop.out" 2>"${TEST_DIR}/auditd-stop.err"
        LOG_INFO "auditd 恢复为启动前状态 (启动前='${prior_active}', 现在='$(systemctl is-active auditd 2>/dev/null)')"
    fi

    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
