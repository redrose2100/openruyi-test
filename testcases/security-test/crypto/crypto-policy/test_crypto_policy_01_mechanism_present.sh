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
# @Desc      :   Security test: the system crypto policy mechanism exists and reports a policy
# @TC        :   TC-SEC-CP-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-policy/crypto_policy_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_crypto_policy_01_mechanism"
POLICY_STATE_DIR="/etc/crypto-policies"

# 注意：本用例会红是**设计预期**（实测 openRuyi 仓里没有 crypto-policies 包，31,044 包 0 命中）。
# 缺包本身就是缺口，不允许改成"取不到就通过"。失败消息必须带
# `dnf list --available crypto-policies` 原文与 /etc/crypto-policies 目录状态，
# 以便区分"我们没装"与"发行版没有"。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # rc 必须单独接（cp_policy_show 不往 stdout 打东西，`$(... || true)` 会拿到空串，
    # 后面 `[ "" -ne 0 ]` 直接报 integer expression expected）。
    show_rc=0
    cp_policy_show "${TEST_DIR}/show.txt" || show_rc=$?
    tool_present=0
    command -v update-crypto-policies >/dev/null 2>&1 && tool_present=1
    LOG_INFO "update-crypto-policies 存在=${tool_present}, --show rc=${show_rc}, 取值='$(tr -d '\r\n' <"${TEST_DIR}/show.txt" | head -c 200)'"

    if [ "${tool_present}" -eq 0 ]; then
        # 工具缺失先装再判（契约：工具缺失先装再判；包不在仓也判红）。
        install_rc=0
        (DNF_INSTALL "crypto-policies") || install_rc=$?
        LOG_INFO "DNF_INSTALL crypto-policies rc=${install_rc}"
        tool_present=0
        command -v update-crypto-policies >/dev/null 2>&1 && tool_present=1
        show_rc=0
        cp_policy_show "${TEST_DIR}/show.txt" || show_rc=$?
        LOG_INFO "安装尝试后: 存在=${tool_present}, --show rc=${show_rc}, 取值='$(tr -d '\r\n' <"${TEST_DIR}/show.txt" | head -c 200)'"
    fi

    timeout 60 rpm -q --whatprovides /usr/bin/update-crypto-policies >"${TEST_DIR}/whatprovides.txt" 2>&1
    wp_rc=$?
    policy=$(tr -d '[:space:]' <"${TEST_DIR}/show.txt" 2>/dev/null | head -c 100)

    if [ -d "${POLICY_STATE_DIR}" ]; then
        state_desc="目录存在; 顶层内容: $(ls -1 "${POLICY_STATE_DIR}" 2>&1 | tr '\n' ' ' | head -c 300)"
    else
        state_desc="目录不存在 (${POLICY_STATE_DIR})"
    fi
    LOG_INFO "policy 机制目录状态: ${state_desc}"

    # 一条判定：机制存在 = 命令可执行 + --show 成功 + 取值为非空策略名 + 机制目录在。
    # 缺任一条都判红；失败消息带上 dnf list --available 原文与目录状态。
    result=1
    detail="结论不成立"
    if [ "${tool_present}" -eq 0 ]; then
        detail="update-crypto-policies 命令不存在 (rpm -q --whatprovides rc=${wp_rc})"
    elif [ "${show_rc}" -ne 0 ]; then
        detail="update-crypto-policies --show 失败 (rc=${show_rc}), stderr='$(tr '\n' ' ' <"${TEST_DIR}/show.txt.err" 2>/dev/null | head -c 300)'"
    elif [ -z "${policy}" ]; then
        detail="update-crypto-policies --show 输出为空"
    elif [ ! -d "${POLICY_STATE_DIR}" ]; then
        detail="机制目录 ${POLICY_STATE_DIR} 不存在"
    else
        result=0
        detail="crypto policy 机制存在，当前策略 ${policy}"
    fi

    echo "object=crypto-policy-mechanism expected=present actual-tool=${tool_present} actual-show-rc=${show_rc} actual-policy='${policy}' detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望系统 crypto policy 机制存在 (update-crypto-policies 可执行 且 --show 成功且取值非空 且 ${POLICY_STATE_DIR} 存在), 实测 tool=${tool_present} show_rc=${show_rc} policy='${policy}', 判定='${detail}'; ${POLICY_STATE_DIR} 状态: ${state_desc}; rpm -q --whatprovides /usr/bin/update-crypto-policies rc=${wp_rc} 输出='$(tr '\n' ' ' <"${TEST_DIR}/whatprovides.txt" | head -c 300)'; dnf list --available crypto-policies 原文: $(timeout 120 dnf list --available crypto-policies 2>&1 | tr '\n' ' ' | head -c 600)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 只清临时目录；安装进来的 crypto-policies 不卸载（它属于发行版基线，卸载会改
    # 被测对象状态，且本用例的判定正是"发行版是否自带该机制"）。
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
