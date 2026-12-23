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
# @Desc      :   Security test: full rpm -Va has no missing files and no checksum mismatches
# @TC        :   TC-SEC-SC-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

# rpm -Va 要遍历全机文件，riscv64 上给足 600 秒。
EXECUTE_T=600
TEST_DIR="/tmp/security_supply_chain_09_rpm_va"
VA_OUT="${TEST_DIR}/rpm-Va.out"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    supply_require_rpm
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 540 rpm -Va >"${VA_OUT}" 2>&1
    va_rc=$?
    total_lines=$(wc -l <"${VA_OUT}")
    LOG_INFO "rpm -Va rc=${va_rc}, 输出 ${total_lines} 行"

    # 分类口径：前 9 个字符是 rpm 的属性位（SM5DLUGTP）。
    #   M = 权限位变化、? = 该测试未执行 —— 契约允许，不计入判红；
    #   5 = 摘要不符（内容被改）、missing = 文件缺失 —— 必须为 0；
    #   S/D/L/U/G/T 等一并按类计数并打印清单，供下结论时判断是不是打包噪声。
    checksum=$(grep -cE '^[SM5DLUGTP?.]*5[SM5DLUGTP?.]*[[:space:]]' "${VA_OUT}")
    missing=$(grep -cE '^missing[[:space:]]' "${VA_OUT}")
    mode_only=$(grep -cE '^[SM5DLUGTP?.]*M[SM5DLUGTP?.]*[[:space:]]' "${VA_OUT}")
    unreadable=$(grep -cE '^[SM5DLUGTP?.]*\?[SM5DLUGTP?.]*[[:space:]]' "${VA_OUT}")
    other=$(grep -cE '^[SM5DLUGTP?.]+[[:space:]]' "${VA_OUT}")
    va_errors=$(grep -ciE 'error:|cannot open|failed' "${VA_OUT}")

    LOG_INFO "分类计数: checksum(5)=${checksum} missing=${missing} mode(M)=${mode_only} unknown(?)=${unreadable} 全部属性行=${other} rpm 自身报错行=${va_errors}"
    # 清单要落日志，不能只有计数（下结论时需要具体文件）。
    if [ "${checksum}" -gt 0 ] || [ "${missing}" -gt 0 ]; then
        LOG_INFO "checksum/missing 清单:"$'\n'"$(grep -E '^[SM5DLUGTP?.]*5[SM5DLUGTP?.]*[[:space:]]|^missing[[:space:]]' "${VA_OUT}" | head -n 50)"
    fi

    result=1
    detail="存在 missing/checksum 异常"
    if [ "${va_errors}" -gt 0 ]; then
        detail="rpm -Va 自身报错 ${va_errors} 行, 结论不可用"
    elif [ "${checksum}" -eq 0 ] && [ "${missing}" -eq 0 ]; then
        result=0
        detail="无 checksum 不符、无文件缺失"
    fi

    echo "object=rpm-Va expected=no-missing-no-checksum actual-checksum=${checksum} actual-missing=${missing} mode=${mode_only} unknown=${unreadable} errors=${va_errors}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "rpm -Va 期望 checksum 不符=0 且 missing=0 (M 与 ? 允许), 实测 checksum=${checksum} missing=${missing} mode=${mode_only} unknown=${unreadable} rpm报错=${va_errors}, 判定='${detail}', 清单: $(grep -E '^[SM5DLUGTP?.]*5[SM5DLUGTP?.]*[[:space:]]|^missing[[:space:]]' "${VA_OUT}" | head -n 10 | tr '\n' ' ' | head -c 600)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
