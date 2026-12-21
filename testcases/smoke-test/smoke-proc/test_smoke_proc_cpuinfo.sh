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
    # 诊断：riscv64 目标机没有 uarch: 但有 isa:，型号字段不是必需项，
    # 先把实际出现的字段名与开头若干行记进日志。
    LOG_INFO "Diagnostics: cpuinfo head: $(head -40 /proc/cpuinfo 2>&1 | tr '\n' '|')"
    LOG_INFO "Diagnostics: cpuinfo field names: $(grep -oE '^[a-zA-Z0-9_]+' /proc/cpuinfo 2>/dev/null | sort -u | tr '\n' ' ')"

    arch=$(uname -m)
    processors=$(grep -c '^processor[[:space:]]*:' /proc/cpuinfo)
    nproc_count=$(nproc 2>"${TEST_DIR}/nproc.err")
    # 必需项按架构取特性字段：x86 用 flags 且含 lm，riscv64 用 isa 且含 rv64，
    # 其它架构（aarch64 等）只要求特性字段存在。型号字段（model name/uarch 等）
    # 不是必需项，只记录实测值，不参与断言。
    case "${arch}" in
        x86_64|amd64|i?86)
            model_field='model name'
            model_re='^model name[[:space:]]*:'
            feature_field='flags'
            feature_re='^(flags|features)[[:space:]]*:'
            feature_hit_re='^(flags|features)[[:space:]]*:.*[[:space:]]lm([[:space:]]|$)'
            feature_need='lm'
            ;;
        riscv64)
            model_field='uarch'
            model_re='^uarch[[:space:]]*:'
            feature_field='isa'
            feature_re='^isa[[:space:]]*:'
            feature_hit_re='^isa[[:space:]]*:.*rv64'
            feature_need='rv64'
            ;;
        *)
            model_field='Hardware|Processor|uarch'
            model_re='^(Hardware|Processor|uarch)[[:space:]]*:'
            feature_field='flags|features|isa'
            feature_re='^(flags|features|isa)[[:space:]]*:'
            feature_hit_re=''
            feature_need=''
            ;;
    esac

    model_lines=$(grep -cE "${model_re}" /proc/cpuinfo)
    feature_lines=$(grep -ciE "${feature_re}" /proc/cpuinfo)
    if [ -n "${feature_hit_re}" ]; then
        token_hits=$(grep -ciE "${feature_hit_re}" /proc/cpuinfo)
    else
        token_hits=${feature_lines}
    fi
    model_value=$(grep -E "${model_re}" /proc/cpuinfo | head -n 1 | cut -d: -f2- | sed -e 's/^[[:space:]]*//')
    LOG_INFO "Diagnostics: model field(${model_field}) lines=${model_lines} value='${model_value}' (仅记录, 不参与断言)"

    test "${nproc_count}" -ge 1 2>/dev/null && test "${processors}" -eq "${nproc_count}" &&
        test "${feature_lines}" -ge 1 && test "${token_hits}" -ge 1
    CHECK_RESULT $? 0 0 "必需项: processors=${processors} nproc='${nproc_count}' ${feature_field}=${feature_lines}行(命中${feature_need:-存在}=${token_hits}); 型号字段=${model_field}: ${model_lines}行值='${model_value}'(缺失仅记录, 不参与断言); 实际: arch=${arch} stderr='$(cat "${TEST_DIR}/nproc.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
