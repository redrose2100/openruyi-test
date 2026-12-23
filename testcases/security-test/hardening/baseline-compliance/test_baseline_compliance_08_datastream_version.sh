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
# @Desc      :   Security test: the datastream/packaging version is traceable to the running distribution version
# @TC        :   TC-SEC-BAS-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/hardening/baseline-compliance/baseline_compliance_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_baseline_compliance_08_datastream_version"

# 判据（S5 规格的两条口径，任一成立即通过）：
#   a) `oscap info` 里出现发行版版本串（VERSION_ID 全文）；
#   b) 提供 datastream 的 SSG 包，其 VERSION 的首个数字段等于发行版主版本。
# 都取不到 → 判红：说明"这份基线内容是给哪个发行版版本做的"无法追溯。
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    bc_require_tools
    DS=$(bc_resolve_ds "${TEST_DIR}")
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    os_release="/etc/os-release"
    if [ ! -r "${os_release}" ]; then
        LOG_ERROR "前置校验失败: ${os_release} 不可读，无法取发行版版本"
        exit 1
    fi
    os_id=$(sed -n 's/^ID=//p' "${os_release}" | head -n 1 | tr -d '"')
    os_ver=$(sed -n 's/^VERSION_ID=//p' "${os_release}" | head -n 1 | tr -d '"')
    os_pretty=$(sed -n 's/^PRETTY_NAME=//p' "${os_release}" | head -n 1 | tr -d '"')
    if [ -z "${os_ver}" ]; then
        LOG_ERROR "前置校验失败: ${os_release} 里没有 VERSION_ID (ID='${os_id}' PRETTY_NAME='${os_pretty}')"
        exit 1
    fi
    os_major=${os_ver%%.*}
    LOG_INFO "发行版: ID='${os_id}' VERSION_ID='${os_ver}' 主版本='${os_major}' PRETTY_NAME='${os_pretty}'"

    info_rc=0
    timeout 120 oscap info "${DS}" >"${TEST_DIR}/info.txt" 2>"${TEST_DIR}/info.err" || info_rc=$?
    if [ "${info_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: oscap info 失败 (期望 rc=0, 实测 rc=${info_rc}); stderr='$(tr '\n' ' ' <"${TEST_DIR}/info.err" | head -c 400)'"
        exit 1
    fi

    ver_hits=$(grep -cF "${os_ver}" "${TEST_DIR}/info.txt" || true)
    LOG_INFO "oscap info 里出现版本串 '${os_ver}' 的行数=${ver_hits}; Version/Generated 行: $(grep -E '^(Version|Generated|Stream):' "${TEST_DIR}/info.txt" | tr '\n' ' ' | head -c 300)"

    ds_pkg=$(timeout 60 rpm -qf "${DS}" 2>/dev/null | head -n 1)
    ssg_ver=""
    if [ -n "${ds_pkg}" ]; then
        ssg_ver=$(timeout 60 rpm -q --qf '%{VERSION}' "${ds_pkg}" 2>/dev/null | head -n 1)
    fi
    ssg_major=${ssg_ver%%.*}
    LOG_INFO "datastream 归属包='${ds_pkg}', 包 VERSION='${ssg_ver}' 首段='${ssg_major}'"

    result=1
    detail="结论不成立"
    if [ "${ver_hits}" -gt 0 ]; then
        result=0
        detail="oscap info 里含发行版版本串 '${os_ver}' (${ver_hits} 行)，版本可追溯"
    elif [ -n "${ssg_ver}" ] && [ "${ssg_major}" = "${os_major}" ]; then
        result=0
        detail="SSG 包版本 '${ssg_ver}' 的首段与发行版主版本 '${os_major}' 一致"
    elif [ -z "${ds_pkg}" ]; then
        detail="datastream 不属于任何已安装包 (rpm -qf 无输出), 且 oscap info 里没有版本串 '${os_ver}'，版本无法追溯"
    else
        detail="oscap info 里没有版本串 '${os_ver}' 且 SSG 包版本 '${ssg_ver}' 的首段 '${ssg_major}' 不等于发行版主版本 '${os_major}'，datastream 与发行版版本无法对应"
    fi

    echo "object=datastream-version expected=traceable-to-${os_ver} actual-oscap-info-hits=${ver_hits} actual-ssg-pkg='${ds_pkg}' actual-ssg-version='${ssg_ver}' detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 datastream 版本与发行版版本可对应 (oscap info 含 '${os_ver}' 或 SSG 包版本首段为 '${os_major}'): 实测 oscap info 命中行=${ver_hits}, 归属包='${ds_pkg:-<无>}' 包版本='${ssg_ver:-<无>}', 判定='${detail}'; /etc/os-release: ID='${os_id}' VERSION_ID='${os_ver}' PRETTY_NAME='${os_pretty}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
