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
# @Desc      :   Security test: systemd-analyze security exposure score of the distro's sshd.service must not get worse than baseline
# @TC        :   TC-SEC-RS-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_runtime_sandbox_05_analyze_security"
BASELINE="${OET_PATH}/testcases/security-test/runtime/runtime-sandbox/baseline/security_score.txt"
UNIT="sshd.service"

# 判据：`systemd-analyze security sshd.service` 的 "Overall exposure level" 数值。
# 该分数 0（最好）~ 10（最差），基线随用例入库，只许变好：实测分数必须 <= 基线。
# 取生效值而非文件文本；基线文件缺失/不可解析判红（没有基线就没有"不退化"的判据）。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"

    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读取 unit 与 systemd-analyze 结果 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi

    # sshd.service 是发行版默认常驻服务之一：unit 不存在本身就是被测问题，先装再判。
    if ! timeout 30 systemctl cat "${UNIT}" >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "openssh-server") || install_rc=$?
        LOG_WARN "sshd.service 不存在, 尝试安装 openssh-server (rc=${install_rc})"
    fi
    if ! timeout 30 systemctl cat "${UNIT}" >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: ${UNIT} 不存在 (期望 openssh-server 提供该 unit, 实测 systemctl cat ${UNIT} 失败); dnf list --available openssh-server: $(timeout 60 dnf list --available openssh-server 2>&1 | tail -n 5 | tr '\n' '|')"
        exit 1
    fi
    if ! command -v systemd-analyze >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: systemd-analyze 不存在 (期望 systemd 包提供, 实测 command -v systemd-analyze 为空); rpm -q --whatprovides systemd-analyze: $(timeout 30 rpm -q --whatprovides systemd-analyze 2>&1 | tr '\n' '|')"
        exit 1
    fi
    if [ ! -r "${BASELINE}" ]; then
        LOG_ERROR "前置缺失: 基线文件不可读 (期望 ${BASELINE}, 实测 $(timeout 10 ls -l "${BASELINE}" 2>&1 | tr '\n' '|'))"
        exit 1
    fi
    LOG_INFO "baseline file content: $(timeout 10 tr '\n' '|' <"${BASELINE}")"
    LOG_INFO "End to prepare the test environment."
}

# 从基线文件取 baseline_max=<数值>；输出空串表示取不到。
function baseline_max() {
    timeout 10 sed -n 's/^[[:space:]]*baseline_max[[:space:]]*=[[:space:]]*\([0-9][0-9.]*\)[[:space:]]*$/\1/p' "${BASELINE}" | head -n 1
}

function run_test() {
    LOG_INFO "Start to run test."

    bmax=$(baseline_max)
    case "${bmax}" in
        '' | *[!0-9.]*)
            LOG_ERROR "前置缺失: 基线文件里取不到 baseline_max (期望一行 baseline_max=<数值>, 实测 '${bmax}'); 原文: $(timeout 10 tr '\n' '|' <"${BASELINE}")"
            exit 1
            ;;
    esac

    timeout 90 systemd-analyze security "${UNIT}" >"${TEST_DIR}/analyze.out" 2>"${TEST_DIR}/analyze.err"
    analyze_rc=$?
    # 分数行形如: "→ Overall exposure level for sshd.service: 9.6 UNSAFE 😨"
    score=$(timeout 10 awk '/Overall exposure level/ { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+(\.[0-9]+)?$/) { print $i; exit } }' "${TEST_DIR}/analyze.out")
    verdict=$(timeout 10 awk '/Overall exposure level/ { print; exit }' "${TEST_DIR}/analyze.out")
    LOG_INFO "analyze rc=${analyze_rc} score='${score}' baseline_max='${bmax}' verdict='${verdict}'"

    case "${score}" in
        '' | *[!0-9.]*)
            LOG_ERROR "取值失败: 解析不到 Overall exposure level 数值 (期望 systemd-analyze security ${UNIT} 输出含该行, 实测 rc=${analyze_rc} '${verdict}'); stderr: $(tr '\n' '|' <"${TEST_DIR}/analyze.err" | head -c 400); 输出尾部: $(tail -n 5 "${TEST_DIR}/analyze.out" | tr '\n' '|' | head -c 400)"
            ;;
    esac

    better=1
    if [ -n "${score}" ]; then
        awk -v s="${score}" -v b="${bmax}" 'BEGIN { exit !(s <= b) }'
        better=$?
    fi
    if [ "${better}" -ne 0 ] && [ -n "${score}" ]; then
        LOG_ERROR "沙箱评分退化: ${UNIT} 实测 ${score} > 基线 ${bmax} (该分数越低越好, 只许变好); 判定行: '${verdict}'; 暴露项最多的 8 行: $(head -n 12 "${TEST_DIR}/analyze.out" | tr '\n' '|' | head -c 800)"
    fi

    [ -n "${score}" ] && [ "${better}" -eq 0 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=systemd-analyze security ${UNIT} 的 Overall exposure level expected <= 基线 ${bmax} (越低越好) actual score='${score}' 判定行='${verdict}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
