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
# @Desc      :   Security test: lynis hardening index stays at or above the recorded baseline
# @TC        :   TC-SEC-LY-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# 实测：qemu 模拟 riscv64 上 `lynis audit system --quick` 单次约 15~20 分钟。
EXECUTE_T=1800
TEST_DIR="/tmp/security_lynis_01_hardening_index"
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BASELINE_FILE="${SCRIPT_DIR}/baseline/hardening-index-openruyi-26.11-riscv64.txt"

# 只断言总分（hardening index）不低于基线，不逐条断言 lynis 的单项：
# index 与条目名跨版本会漂（3.1.6 的 720+ 项里有大量命名/启停变化），逐条断言必成永久红。
# 本用例是防退化哨兵：总分掉了说明镜像硬化程度回退到基线之下。
function load_baseline() {
    local value
    if [ ! -f "${BASELINE_FILE}" ]; then
        LOG_ERROR "缺少基线文件 ${BASELINE_FILE}: 期望入库一份在 openRuyi 镜像上实测的 hardening index, 实测文件不存在"
        exit 1
    fi
    # 基线首行是 '#' 开头的采数元信息（镜像版本、lynis 版本、日期），
    # 只从非注释行取 hardening_index=NN，避免把注释里的数字当成阈值。
    value=$(grep -v '^[[:space:]]*#' "${BASELINE_FILE}" | sed -n 's/^[[:space:]]*hardening_index=\([0-9][0-9]*\)[[:space:]]*$/\1/p' | tail -n 1)
    if [ -z "${value}" ]; then
        LOG_ERROR "基线文件 ${BASELINE_FILE} 缺少 hardening_index=NN (期望形如 'hardening_index=63'), 实测内容: $(tr '\n' ' ' <"${BASELINE_FILE}" | head -c 500)"
        exit 1
    fi
    BASELINE_INDEX="${value}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"

    # 子 shell 归一化 DNF_INSTALL 的 255：lynis 在仓库里取不到时必须判红，
    # 不能变成"包不存在, skip"（那条 255 会被 mugen 记成 skipped）。
    install_rc=0
    (DNF_INSTALL "lynis") || install_rc=$?
    if [ "${install_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: DNF_INSTALL \"lynis\" 未成功 (期望 rc=0, 实测 rc=${install_rc}); 包名 lynis 未成功安装, 无法做 hardening index 评估"
        exit 1
    fi

    if ! command -v lynis >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: lynis 命令不存在 (期望 lynis 包提供 /usr/bin/lynis, 实测 command -v lynis 为空)"
        exit 1
    fi

    lynis_version=$(lynis --version 2>/dev/null | head -n 1 | tr -d '[:space:]')
    LOG_INFO "lynis version: ${lynis_version:-unknown}"

    load_baseline
    LOG_INFO "hardening index 基线: ${BASELINE_INDEX} (来源 ${BASELINE_FILE}: $(grep '^#' "${BASELINE_FILE}" | head -n 1))"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 1500 lynis audit system --quick --no-colors >"${TEST_DIR}/lynis.log" 2>&1
    lynis_rc=$?
    LOG_INFO "lynis rc=${lynis_rc}, 日志 $(wc -l <"${TEST_DIR}/lynis.log") 行"
    CHECK_RESULT "${lynis_rc}" 0 0 "lynis audit system 期望 rc=0, 实测 rc=${lynis_rc}; 日志尾部: $(tail -n 5 "${TEST_DIR}/lynis.log" | tr '\n' ' ' | head -c 600)"

    # 报告行形如: "  Hardening index : 63 [#############       ]"
    index=$(sed -n 's/.*Hardening index[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "${TEST_DIR}/lynis.log" | tail -n 1)
    if [ -z "${index}" ]; then
        LOG_ERROR "未能从 lynis 报告取到 'Hardening index : N' (期望报告含该行, 实测无匹配); 报告尾部: $(tail -n 20 "${TEST_DIR}/lynis.log" | tr '\n' ' ' | head -c 800)"
        exit 1
    fi
    LOG_INFO "hardening index: measured=${index} baseline=${BASELINE_INDEX}"

    test "${index}" -ge "${BASELINE_INDEX}"
    CHECK_RESULT $? 0 0 "hardening index 期望不低于基线 ${BASELINE_INDEX}, 实测 ${index} (域名: image=openRuyi 26.11 riscv64, lynis=${lynis_version:-unknown})"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # lynis 运行态文件会留在 /var/log，属于用例副作用，随用例清掉。
    rm -rf "${TEST_DIR}"
    rm -f /var/log/lynis.log /var/log/lynis-report.dat
    DNF_REMOVE 1 "lynis"
    LOG_INFO "End to restore the test environment."
}

main "$@"
