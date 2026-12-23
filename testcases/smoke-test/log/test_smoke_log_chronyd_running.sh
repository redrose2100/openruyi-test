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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: the chronyd service is active and running as a process
# @TC        :   TC-SMOKE-LOG-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_chronyd_running"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "chrony package: $(rpm -q chrony 2>&1 || true)"
    LOG_INFO "chronyd is-enabled: $(systemctl is-enabled chronyd 2>&1 || true)"
    LOG_INFO "chronyd is-active: $(systemctl is-active chronyd 2>&1 || true)"
    LOG_INFO "chronyd status: $(systemctl status --no-pager --lines=0 chronyd 2>&1 || true)"
    if ! systemctl is-active --quiet chronyd; then
        LOG_INFO "chronyd journal (tail 20): $(journalctl -u chronyd -n 20 --no-pager 2>&1 || true)"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    state=$(systemctl is-active chronyd.service 2>"${TEST_DIR}/active.err")
    pids=$(proc_pids_by_name chronyd | wc -l)
    tracked=$(chronyc tracking 2>/dev/null | head -n 1)

    # 原文按行保留边界（Result=| 这种空值形态可见），另给 key 计数，用来区分
    # “字段真的不存在”和“-p 名字写错”。
    show_raw=$(systemctl show chronyd -p ConditionResult -p LoadState -p ActiveState -p Result 2>&1 | sed -n '1,8p' | tr '\n' '|')
    LOG_INFO "diag: chronyd show raw: ${show_raw}"
    LOG_INFO "diag: chronyd show keys: $(systemctl show chronyd 2>/dev/null | grep -cE '^(ConditionResult|Result)=') (2=两个 key 都存在, 1/0=缺)"
    cond=$(printf '%s\n' "${show_raw}" | tr '|' ' ')
    load_state=$(printf '%s\n' "${cond}" | tr ' ' '\n' | sed -n 's/^LoadState=//p')
    cond_result=$(printf '%s\n' "${cond}" | tr ' ' '\n' | sed -n 's/^ConditionResult=//p')
    unit_result=$(printf '%s\n' "${cond}" | tr ' ' '\n' | sed -n 's/^Result=//p')
    # 四态显式标出：keys 回答“本机 systemd 有没有这个 property”，raw_has_result
    # 回答“这次 -p 请求有没有拿到它”。两者合看才能把 -p 拼错与真正的属性缺失分开。
    raw_has_result=$(printf '%s\n' "${cond}" | tr ' ' '\n' | grep -c '^Result=')
    keys_have=$(systemctl show chronyd 2>/dev/null | grep -cE '^(ConditionResult|Result)=')
    if [ "${keys_have}" -lt 2 ]; then
        result_state='property-absent(该属性在本机 systemd 不存在)'
    elif [ "${raw_has_result}" -eq 0 ]; then
        result_state='p-option-misspelled(-p 名写错, 全量输出里有 Result)'
    elif [ -n "${unit_result}" ]; then
        result_state="value-present(非空: ${unit_result})"
    else
        result_state='empty-value(属性存在但值为空)'
    fi
    LOG_INFO "diag: chronyd Result state=${result_state} (raw_has_result=${raw_has_result} keys=${keys_have})"
    chrony_rpm=$(rpm -q chrony 2>&1 || true)
    unit_files=$(systemctl list-unit-files 2>&1 | grep -Ei 'chrony|timesync|ntp' || true)
    clock_sync=$(timedatectl 2>&1 | grep -E 'System clock synchronized|NTP service' || true)
    LOG_INFO "diag: rpm -q chrony: ${chrony_rpm}"
    LOG_INFO "diag: time units: ${unit_files}"
    LOG_INFO "diag: timedatectl: ${clock_sync}"

    verdict=''
    # 单元不存在是默认配置缺口（仓库 repodata 有 chrony/systemd-timesyncd/openntpd），
    # 不是跳过理由：置 product-candidate 判红，包、time 单元、时钟同步证据随失败消息带出。
    if [ "${load_state}" = "not-found" ]; then
        LOG_ERROR "chronyd unit not found: LoadState=${load_state} rpm='${chrony_rpm}'"
        verdict="判定=product-candidate(单元不存在: LoadState=not-found)"
    fi

    # po 批准的二分支：ConditionResult=no 视为环境（systemd Condition 未满足），
    # 记 skipped（exit 255）；但 unit not-found 已在上方判红，不再按 ConditionResult 跳过。
    # ConditionResult=yes 且有非空 Result 且非 success 才是缺陷候选，
    # Result 为空（老 systemd 无该字段）只记 unknown。
    if [ "${cond_result}" = "no" ] && [ -z "${verdict}" ]; then
        LOG_WARN "chronyd skipped: systemd Condition not met (${cond})"
        exit 255
    fi

    if [ -z "${verdict}" ]; then
        if [ -z "${cond_result}" ]; then
            verdict="判定=unknown(拿不到 ConditionResult 字段, 不猜成环境)"
        elif [ -z "${unit_result}" ]; then
            verdict="判定=unknown(Result 字段缺失: ${result_state})"
        elif [ "${unit_result}" != "success" ]; then
            journal=$(journalctl -u chronyd -n 30 --no-pager 2>&1 | tr '\n' '|')
            LOG_ERROR "diag: chronyd journal (tail 30): ${journal}"
            verdict="判定=product-candidate(ConditionResult=yes 但 Result=${unit_result}) journal='${journal}'"
        fi
    fi

    test -z "${verdict}" && test "${state}" = "active" && test "${pids}" -ge 1
    CHECK_RESULT $? 0 0 "chronyd 服务应为 active 且有守护进程, 实际: state='${state}' pids=${pids} tracking='${tracked}' cond='${cond}' raw='${show_raw}' ${verdict} rpm='${chrony_rpm}' unit_files='${unit_files}' clock='${clock_sync}' stderr='$(cat "${TEST_DIR}/active.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
