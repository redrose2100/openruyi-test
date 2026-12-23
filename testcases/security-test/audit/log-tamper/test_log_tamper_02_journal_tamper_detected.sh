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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: a single-byte mutation of a journal copy MUST be detected by journalctl --verify (proof the assertion can fail)
# @TC        :   TC-SEC-LT-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=240

TEST_DIR="/tmp/sec_log_tamper_02_journal_tamper_detected"
ORIGINAL_JOURNAL=""

# 本用例是"断言必须能失败"的自证：日志防篡改的前提是校验器真的会发现改动。
# 步骤：
#   1) 从 /var/log/journal（退回 /run/log/journal）取一个真实 journal 文件；
#   2) 原样复制一份到 /tmp，`journalctl --verify --file` 必须 PASS —— 否则校验器
#      本身坏了，后续"改字节必须报错"不能构成证据，按前置失败判红；
#   3) 原地改 1 个字节（在候选偏移上逐次尝试，每次都是单字节），`--verify`
#      必须报错（rc!=0 或输出含 FAIL/Invalid）。全未被发现才判红。
# 副本全部落在 ${TEST_DIR}，post_test 整目录删除，不动 /var/log/journal。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function pick_journal() {
    local candidate
    # 优先挑大于 1MiB 的活跃文件：里面一定有成形的 object，改字节才有意义。
    candidate=$(find /var/log/journal -type f -name '*.journal' -size +1M 2>/dev/null | head -n 1)
    [ -n "${candidate}" ] || candidate=$(find /run/log/journal -type f -name '*.journal' -size +1M 2>/dev/null | head -n 1)
    [ -n "${candidate}" ] || candidate=$(find /var/log/journal /run/log/journal -type f -name '*.journal' 2>/dev/null | head -n 1)
    printf '%s' "${candidate}"
}

function run_test() {
    LOG_INFO "Start to run test."

    if ! command -v journalctl >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: journalctl 不存在 (期望 systemd 提供 journalctl, 实测 command -v journalctl 为空)"
        exit 1
    fi

    ORIGINAL_JOURNAL=$(pick_journal)
    if [ -z "${ORIGINAL_JOURNAL}" ]; then
        LOG_ERROR "前置缺失: 找不到任何 journal 文件 (期望 /var/log/journal 或 /run/log/journal 下有 *.journal, 实测 0 个); journalctl --header: $(timeout 30 journalctl --header 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    size=$(timeout 10 stat -c '%s' "${ORIGINAL_JOURNAL}" 2>/dev/null)
    case "${size}" in
        '' | *[!0-9]*)
            LOG_ERROR "前置校验失败: 取不到 ${ORIGINAL_JOURNAL} 的大小 (期望 stat -c %s 输出整数, 实测 '${size}')"
            exit 1
            ;;
    esac
    LOG_INFO "样本 journal: ${ORIGINAL_JOURNAL} size=${size} bytes"

    cp -f "${ORIGINAL_JOURNAL}" "${TEST_DIR}/baseline.journal"
    timeout 120 journalctl --verify --file "${TEST_DIR}/baseline.journal" >"${TEST_DIR}/baseline.out" 2>&1
    baseline_rc=$?
    if [ "${baseline_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 未改动的副本本身就没通过校验 (期望 journalctl --verify --file 未改副本 rc=0, 实测 rc=${baseline_rc}); 输出: $(head -n 10 "${TEST_DIR}/baseline.out" | tr '\n' '|' | head -c 500)"
        exit 1
    fi
    LOG_INFO "未改动副本校验通过 (rc=0): $(head -n 2 "${TEST_DIR}/baseline.out" | tr '\n' ' ')"

    detected=0
    detected_offset=""
    detected_output=""
    tried=""
    for offset in 208 216 4096 8192 $((size / 2)) $((size - 128)); do
        if [ "${offset}" -le 0 ] || [ "${offset}" -ge "${size}" ]; then
            continue
        fi
        cp -f "${ORIGINAL_JOURNAL}" "${TEST_DIR}/tampered.journal"
        orig_byte=$(timeout 10 dd if="${TEST_DIR}/tampered.journal" bs=1 skip="${offset}" count=1 2>/dev/null | od -An -tu1 | tr -d ' \n')
        [ -n "${orig_byte}" ] || continue
        new_byte=$(((orig_byte + 1) % 256))
        printf "\\$(printf '%03o' "${new_byte}")" | timeout 10 dd of="${TEST_DIR}/tampered.journal" bs=1 seek="${offset}" count=1 conv=notrunc 2>/dev/null
        if ! cmp -s "${ORIGINAL_JOURNAL}" "${TEST_DIR}/tampered.journal"; then
            tried="${tried} ${offset}:${orig_byte}->${new_byte}"
        else
            LOG_WARN "offset=${offset} 改字节后副本与原文件相同, 跳过该偏移"
            continue
        fi
        timeout 120 journalctl --verify --file "${TEST_DIR}/tampered.journal" >"${TEST_DIR}/tampered.out" 2>&1
        tamper_rc=$?
        if [ "${tamper_rc}" -ne 0 ] || grep -qE 'FAIL|Invalid|corrupt|not a journal|Bad message' "${TEST_DIR}/tampered.out"; then
            detected=1
            detected_offset="${offset}"
            detected_output=$(head -n 10 "${TEST_DIR}/tampered.out" | tr '\n' '|' | head -c 600)
            break
        fi
        LOG_WARN "offset=${offset} 单字节改动未被 journalctl --verify 发现 (rc=${tamper_rc}), 换下一个偏移"
    done

    LOG_INFO "已尝试的单字节改动:${tried:- <none>}; 命中偏移=${detected_offset:-<none>} 校验输出=${detected_output:-<none>}"
    if [ "${detected}" -eq 0 ]; then
        LOG_ERROR "篡改未被发现: 对 ${ORIGINAL_JOURNAL} 的多处单字节改动全部通过 journalctl --verify (期望任一单字节改动即 rc!=0 或含 FAIL/Invalid)"
    fi

    [ "${detected}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=journal 单字节篡改后的 journalctl --verify expected 必须报错 (rc!=0 或输出含 FAIL/Invalid) actual detected=${detected} 命中偏移=${detected_offset:-<none>} 输出=${detected_output:-<none>}; 尝试记录:${tried:- <none>}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
