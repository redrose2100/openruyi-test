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
# @Desc      :   Security test: /etc/crypto-policies/state agrees with update-crypto-policies --show
# @TC        :   TC-SEC-CP-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-policy/crypto_policy_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_policy_04_state_consistency"
POLICY_STATE_DIR="/etc/crypto-policies/state"

# 判据：落盘状态（state/CURRENT.pol）必须与 `update-crypto-policies --show` 的返回值一致。
# 两者不一致意味着"有人直接改了 state 文件/回滚了 policy 而服务仍按旧策略跑"，
# 这比"没有机制"更危险：界面显示的 policy 不是生效的 policy。
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    show_rc=$(cp_policy_show "${TEST_DIR}/show.txt" || true)
    shown=$(tr -d '[:space:]' <"${TEST_DIR}/show.txt" 2>/dev/null | head -c 100)
    LOG_INFO "update-crypto-policies --show rc=${show_rc} 取值='${shown}'"

    if [ -d "${POLICY_STATE_DIR}" ]; then
        state_listing=$(ls -1 "${POLICY_STATE_DIR}" 2>&1 | tr '\n' ' ' | head -c 400)
    else
        state_listing="<目录不存在>"
    fi
    LOG_INFO "state 目录 ${POLICY_STATE_DIR} 内容: ${state_listing}"

    state_file="${POLICY_STATE_DIR}/CURRENT.pol"
    recorded=""
    if [ -s "${state_file}" ]; then
        recorded=$(tr -d '[:space:]' <"${state_file}" | head -c 100)
    fi
    LOG_INFO "落盘状态 ${state_file} 取值='${recorded}'"

    result=1
    detail="结论不成立"
    if [ ! -d "${POLICY_STATE_DIR}" ]; then
        detail="机制缺失: ${POLICY_STATE_DIR} 不存在 (crypto-policies 未安装/未启用)，没有可比对的落盘状态"
    elif [ ! -s "${state_file}" ]; then
        detail="机制缺失: ${state_file} 不存在或为空, 目录内容='${state_listing}'"
    elif [ "${show_rc}" -ne 0 ]; then
        detail="update-crypto-policies --show 失败 (rc=${show_rc})，无法比对"
    elif [ -z "${shown}" ]; then
        detail="update-crypto-policies --show 输出为空，无法比对"
    elif [ "${shown}" != "${recorded}" ]; then
        detail="不一致: show='${shown}' 而 state/CURRENT.pol='${recorded}'"
    else
        result=0
        detail="落盘状态与 --show 一致 (${shown})"
    fi

    echo "object=crypto-policy-state expected=consistent-with-show actual-show='${shown}' actual-recorded='${recorded}' detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 ${POLICY_STATE_DIR}/CURRENT.pol 与 update-crypto-policies --show 一致, 实测 show='${shown}' (rc=${show_rc}) state='${recorded}', 判定='${detail}'; ${POLICY_STATE_DIR} 内容: ${state_listing}; dnf list --available crypto-policies 原文: $(timeout 120 dnf list --available crypto-policies 2>&1 | tr '\n' ' ' | head -c 500)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
