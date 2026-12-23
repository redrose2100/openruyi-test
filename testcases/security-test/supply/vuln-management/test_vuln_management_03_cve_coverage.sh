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
# @Desc      :   Security test: the three CVE suites stay consistent (json cases[] == .sh count) and above the coverage baseline
# @TC        :   TC-SEC-VM-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# 纯静态检查：只读仓库文件（suite2cases json + testcases 目录），不依赖机器上的
# 仓库副本、不联网、不需要被测系统的任何状态。
EXECUTE_T=120
TEST_DIR="/tmp/security_vuln_management_03_cve_coverage"
BASELINE_FILE="${OET_PATH}/testcases/security-test/supply/vuln-management/baseline/cve_coverage.txt"
SUITES="cve-kernel-2011-2017 cve-kernel-2018-2021 cve-kernel-2022-2026"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    if [ ! -s "${BASELINE_FILE}" ]; then
        LOG_ERROR "前置校验失败: 基线文件缺失 (期望 ${BASELINE_FILE} 存在且非空, 实测不存在); 基线必须随用例入库"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    min_total=$(sed -n 's/^min_total=//p' "${BASELINE_FILE}" | head -n 1)
    total=0
    mismatch=""
    : >"${TEST_DIR}/table.txt"

    for suite in ${SUITES}; do
        json_file="${OET_PATH}/suite2cases/security-test/cve/${suite}.json"
        case_dir="${OET_PATH}/testcases/security-test/cve/${suite}"
        if [ ! -s "${json_file}" ] || [ ! -d "${case_dir}" ]; then
            printf '%s json=%s sh=%s\n' "${suite}" "$([ -s "${json_file}" ] && echo ok || echo missing)" \
                "$([ -d "${case_dir}" ] && echo ok || echo missing)" >>"${TEST_DIR}/table.txt"
            mismatch="${mismatch} ${suite}(json或目录缺失)"
            continue
        fi
        json_cnt=$(grep -c '"name"' "${json_file}" || true)
        sh_cnt=$(find "${case_dir}" -maxdepth 1 -name '*.sh' -type f | wc -l)
        printf '%s json=%s sh=%s\n' "${suite}" "${json_cnt}" "${sh_cnt}" >>"${TEST_DIR}/table.txt"
        total=$((total + json_cnt))
        if [ "${json_cnt}" -ne "${sh_cnt}" ]; then
            mismatch="${mismatch} ${suite}(json=${json_cnt} sh=${sh_cnt})"
        fi
    done

    LOG_INFO "逐套统计（json 的 cases[] 条数 与 .sh 数）: $(tr '\n' '|' <"${TEST_DIR}/table.txt")"
    LOG_INFO "三套合计=${total}, 基线下限 min_total=${min_total}"

    result=1
    detail=""
    if ! printf '%s' "${min_total}" | grep -qE '^[0-9]+$'; then
        detail="基线文件里取不到数字下限 (min_total='${min_total}')"
    elif [ -n "${mismatch}" ]; then
        detail="套内 json 与 .sh 不一致或文件缺失:${mismatch}"
    elif [ "${total}" -lt "${min_total}" ]; then
        detail="三套 CVE 用例合计 ${total} 低于基线下限 ${min_total}（覆盖率下降）"
    else
        result=0
        detail="三套 json 与 .sh 逐套一致，合计 ${total} >= ${min_total}"
    fi

    echo "object=cve-suite-coverage expected=consistent-and->=baseline actual-total=${total} baseline=${min_total} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望三个 CVE 套的 json cases[] 数与目录 .sh 数逐套一致且合计不低于基线: 实测 $(tr '\n' ' ' <"${TEST_DIR}/table.txt"), 合计=${total} 基线=${min_total}, 判定='${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
