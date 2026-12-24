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
# @Desc      :   Security test: repo metadata package count vs rpmdb stays within the committed baseline
# @TC        :   TC-SEC-VM-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_vuln_management_01_counts"
BASELINE_FILE="${OET_PATH}/testcases/security-test/supply/vuln-management/baseline/counts.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    if [ ! -s "${BASELINE_FILE}" ]; then
        LOG_ERROR "前置校验失败: 基线文件缺失 (期望 ${BASELINE_FILE} 存在且非空, 实测不存在); 基线必须随用例入库, 不允许现场生成"
        exit 1
    fi
    if ! command -v rpm >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: rpm 不可用 (期望 rpm 提供 /usr/bin/rpm), 无法读取本机 rpmdb"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # installed_min 基线：实测镜像 rpmdb 308~313 个包，基线取 300 留余量。
    repo_min=$(sed -n 's/^repo_pkgs_min=//p' "${BASELINE_FILE}" | head -n 1)
    inst_min=$(sed -n 's/^installed_min=//p' "${BASELINE_FILE}" | head -n 1)
    delta_max=$(sed -n 's/^delta_max=//p' "${BASELINE_FILE}" | head -n 1)

    repoquery_rc=0
    timeout 240 dnf repoquery --available --qf '%{name}\n' >"${TEST_DIR}/available.txt" 2>"${TEST_DIR}/repoquery.err" || repoquery_rc=$?
    if [ "${repoquery_rc}" -ne 0 ] || [ ! -s "${TEST_DIR}/available.txt" ]; then
        # repoquery 在部分 dnf 版本里由 dnf-plugins-core 提供；缺失先装再判。
        install_rc=0
        (DNF_INSTALL "dnf-plugins-core") || install_rc=$?
        LOG_WARN "dnf repoquery rc=${repoquery_rc}, 已尝试安装 dnf-plugins-core (rc=${install_rc})"
        repoquery_rc=0
        timeout 240 dnf repoquery --available --qf '%{name}\n' >"${TEST_DIR}/available.txt" 2>"${TEST_DIR}/repoquery.err" || repoquery_rc=$?
    fi
    if [ "${repoquery_rc}" -ne 0 ] || [ ! -s "${TEST_DIR}/available.txt" ]; then
        LOG_ERROR "前置校验失败: 取不到仓库可用包清单 (期望 dnf repoquery --available 成功, 实测 rc=${repoquery_rc}); stderr: $(tr '\n' ' ' <"${TEST_DIR}/repoquery.err" | head -c 300); dnf list --available dnf-plugins-core 原文: $(timeout 120 dnf list --available dnf-plugins-core 2>&1 | tr '\n' ' ' | head -c 300)"
        exit 1
    fi

    avail=$(sort -u "${TEST_DIR}/available.txt" | wc -l)
    inst=$(timeout 120 rpm -qa | wc -l)
    delta=$((avail - inst))
    LOG_INFO "读数命令原文: avail <- 'dnf repoquery --available --qf %{name}\\n | sort -u | wc -l'; inst <- 'rpm -qa | wc -l'"
    LOG_INFO "仓库可用包名数 avail=${avail}, rpmdb 包数 inst=${inst}, delta=${delta}; 基线 repo_pkgs_min=${repo_min} installed_min=${inst_min} delta_max=${delta_max}"

    result=1
    detail=""
    if ! printf '%s' "${repo_min}" | grep -qE '^[0-9]+$' ||
        ! printf '%s' "${inst_min}" | grep -qE '^[0-9]+$' ||
        ! printf '%s' "${delta_max}" | grep -qE '^[0-9]+$'; then
        detail="基线文件里取不到数字阈值 (repo_pkgs_min='${repo_min}' installed_min='${inst_min}' delta_max='${delta_max}')"
    elif [ "${avail}" -lt "${repo_min}" ]; then
        detail="仓库可用包数 ${avail} 低于基线下限 ${repo_min} (repodata 缺失或未同步)"
    elif [ "${inst}" -lt "${inst_min}" ]; then
        detail="已安装包数 ${inst} 低于基线下限 ${inst_min} (rpmdb 被清或镜像不完整)"
    elif [ "${inst}" -gt "${avail}" ]; then
        detail="已安装包数 ${inst} 超过仓库可用包名数 ${avail}, rpmdb 里有仓库之外来源的包"
    elif [ "${delta}" -gt "${delta_max}" ]; then
        detail="avail-inst 差值 ${delta} 超过基线 ${delta_max}, repodata 与 rpmdb 严重不一致"
    else
        result=0
        detail="avail/inst/delta 均在基线内且 inst<=avail"
    fi

    echo "object=repodata-vs-rpmdb expected=within-baseline actual-avail=${avail} actual-inst=${inst} delta=${delta} baseline='repo_pkgs_min=${repo_min} installed_min=${inst_min} delta_max=${delta_max}' detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 repodata 与 rpmdb 计数在基线内 (avail>=${repo_min} inst>=${inst_min} inst<=avail delta<=${delta_max}), 实测 avail=${avail} inst=${inst} delta=${delta}, 判定='${detail}', dnf repoquery stderr: $(tr '\n' ' ' <"${TEST_DIR}/repoquery.err" | head -c 200)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
