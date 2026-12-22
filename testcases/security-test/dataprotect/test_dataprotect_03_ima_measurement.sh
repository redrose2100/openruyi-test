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
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   Security test: IMA runtime measurements grow and violations do not
# @TC        :   TC-SEC-DP-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_dataprotect_03_ima"
IMA_DIR="/sys/kernel/security/ima"

function read_int_file() {
    local path=$1 value
    value=$(cat "${path}" 2>/dev/null | tr -d '[:space:]')
    case "${value}" in
        '' | *[!0-9]*) return 1 ;;
    esac
    printf '%s' "${value}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"

    cmdline=$(cat /proc/cmdline 2>/dev/null)
    ima_params=$(printf '%s\n' "${cmdline}" | grep -oE '(^|[[:space:]])(ima_policy|ima_appraise)=[^[:space:]]+' | tr '\n' ' ')
    LOG_INFO "cmdline: ${cmdline}"
    LOG_INFO "ima 引导参数: ${ima_params:-<none>}"

    # 没有 IMA 引导参数时内核不会做度量/评估，本用例不可能完成：改引导参数并重启
    # 才能具备条件，属于"环境根本不可能"，用 255 跳过并打出判据。
    if [ -z "${ima_params}" ]; then
        LOG_INFO "skip_reason=ima_not_enabled cmdline=${cmdline}"
        exit 255
    fi

    # 有引导参数但 securityfs 下没有 ima 节点，说明内核未启用 IMA 或 securityfs 没挂：
    # 这是产品/镜像问题，判红，并把 mount 与 /sys/kernel/security 的实际内容留证。
    if [ ! -d "${IMA_DIR}" ]; then
        LOG_ERROR "前置校验失败: ${IMA_DIR} 不存在 (期望含 ima_policy/ima_appraise 引导参数时该目录存在, 实测不存在); mount | grep securityfs: $(mount | grep -i securityfs | tr '\n' ' ' | head -c 400); ls /sys/kernel/security/: $(ls -1 /sys/kernel/security/ 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    if ! count_before=$(read_int_file "${IMA_DIR}/runtime_measurements_count"); then
        LOG_ERROR "前置校验失败: 无法读取 ${IMA_DIR}/runtime_measurements_count (期望是整数, 实测 '$(cat "${IMA_DIR}/runtime_measurements_count" 2>&1 | tr '\n' ' ' | head -c 200)'); ls ${IMA_DIR}: $(ls -1 "${IMA_DIR}" 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    if ! violations_before=$(read_int_file "${IMA_DIR}/violations"); then
        LOG_ERROR "前置校验失败: 无法读取 ${IMA_DIR}/violations (期望是整数, 实测 '$(cat "${IMA_DIR}/violations" 2>&1 | tr '\n' ' ' | head -c 200)')"
        exit 1
    fi
    LOG_INFO "IMA 初始状态: runtime_measurements_count=${count_before} violations=${violations_before}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 制造一次新的度量事件：复制一个二进制到测试目录再执行。策略含
    # measure func=BPRM_CHECK 时会新增一条度量记录；不含时计数不涨也不判红
    # （只断言计数>0 与 violations 不增长，避免把具体策略形态当成本用例的断言）。
    cp /bin/true "${TEST_DIR}/probe.bin"
    cp_rc=$?
    chmod 755 "${TEST_DIR}/probe.bin"
    "${TEST_DIR}/probe.bin"
    exec_rc=$?
    test "${cp_rc}" -eq 0 && test "${exec_rc}" -eq 0
    CHECK_RESULT $? 0 0 "前置动作: 复制并执行 probe.bin 期望成功 (期望 cp rc=0 exec rc=0, 实测 cp=${cp_rc} exec=${exec_rc})"

    count_after=$(read_int_file "${IMA_DIR}/runtime_measurements_count")
    read_count_rc=$?
    violations_after=$(read_int_file "${IMA_DIR}/violations")
    read_viol_rc=$?
    test "${read_count_rc}" -eq 0 && test "${read_viol_rc}" -eq 0
    CHECK_RESULT $? 0 0 "执行 probe 后期望仍能读到 IMA 计数 (期望 rc=0/0, 实测 runtime_measurements_count rc=${read_count_rc} violations rc=${read_viol_rc})"

    LOG_INFO "IMA 现状态: runtime_measurements_count=${count_after} violations=${violations_after} (delta_count=$((count_after - count_before)) delta_violations=$((violations_after - violations_before)))"

    # 计数为 0 说明内核根本没在度量（引导参数写了但策略没生效），属于"看起来跑了"的假绿。
    test "${count_after}" -gt 0
    CHECK_RESULT $? 0 0 "runtime_measurements_count 期望 > 0 (期望内核已按 ima 策略度量, 实测 ${count_after}); 引导参数: ${ima_params}"

    # 度量计数不能倒退（IMA 计数只增），倒退说明读到的是别的文件或内核行为异常。
    test "${count_after}" -ge "${count_before}"
    CHECK_RESULT $? 0 0 "runtime_measurements_count 期望不倒退 (期望 >=${count_before}, 实测 ${count_after})"

    # violations 是完整性违例计数，正常系统上不应增长。
    test "${violations_after}" -le "${violations_before}"
    CHECK_RESULT $? 0 0 "IMA violations 期望不增长 (期望 <=${violations_before}, 实测 ${violations_after})"

    sample=$(head -n 1 "${IMA_DIR}/ascii_runtime_measurements" 2>/dev/null)
    test -n "${sample}"
    CHECK_RESULT $? 0 0 "ascii_runtime_measurements 期望可读且非空 (期望至少 1 行, 实测 '$(printf '%s' "${sample}" | head -c 200)'); ls ${IMA_DIR}: $(ls -1 "${IMA_DIR}" 2>&1 | tr '\n' ' ' | head -c 400)"
    LOG_INFO "度量样例: $(printf '%s' "${sample}" | head -c 300)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
