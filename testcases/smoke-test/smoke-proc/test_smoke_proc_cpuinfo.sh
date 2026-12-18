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
# @Desc      :   Smoke test: /proc/cpuinfo describes the same CPUs as nproc reports
# @TC        :   TC-SMOKE-PROC-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_cpuinfo"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    # 诊断：riscv64 上 uarch: 在本机不存在（model_lines=0），而字段清单未知，
    # 先把实际出现的字段名与开头若干行记进日志，供下一轮写死断言用。
    LOG_INFO "Diagnostics: cpuinfo head: $(head -40 /proc/cpuinfo 2>&1 | tr '\n' '|')"
    LOG_INFO "Diagnostics: cpuinfo field names: $(grep -oE '^[a-zA-Z0-9_]+' /proc/cpuinfo 2>/dev/null | sort -u | tr '\n' ' ')"

    arch=$(uname -m)
    processors=$(grep -c '^processor[[:space:]]*:' /proc/cpuinfo)
    nproc_count=$(nproc 2>"${TEST_DIR}/nproc.err")
    # 型号/特性字段按架构命名：x86 用 model name/flags，riscv64 用 uarch/isa，
    # 其它架构（aarch64 等）用 Hardware|Processor|Features 等对应写法。
    case "${arch}" in
        x86_64|amd64|i?86)
            model_field='model name'
            feature_field='flags'
            model_lines=$(grep -cE '^model name[[:space:]]*:' /proc/cpuinfo)
            feature_lines=$(grep -ciE '^(flags|features)[[:space:]]*:' /proc/cpuinfo)
            ;;
        riscv64)
            model_field='uarch'
            feature_field='isa'
            model_lines=$(grep -cE '^uarch[[:space:]]*:' /proc/cpuinfo)
            feature_lines=$(grep -cE '^isa[[:space:]]*:' /proc/cpuinfo)
            ;;
        *)
            model_field='Hardware|Processor|uarch'
            feature_field='flags|features|isa'
            model_lines=$(grep -cE '^(Hardware|Processor|uarch)[[:space:]]*:' /proc/cpuinfo)
            feature_lines=$(grep -ciE '^(flags|features|isa)[[:space:]]*:' /proc/cpuinfo)
            ;;
    esac

    test "${nproc_count}" -ge 1 2>/dev/null && test "${processors}" -eq "${nproc_count}" &&
        test "${model_lines}" -ge 1 && test "${feature_lines}" -eq "${processors}"
    CHECK_RESULT $? 0 0 "cpuinfo 的 processor 数应等于 nproc 且每个 CPU 都有型号(${model_field}, 至少 1 行)与特性(${feature_field})字段, 实际: arch=${arch} processors=${processors} nproc='${nproc_count}' model_lines=${model_lines} feature_lines=${feature_lines} stderr='$(cat "${TEST_DIR}/nproc.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
