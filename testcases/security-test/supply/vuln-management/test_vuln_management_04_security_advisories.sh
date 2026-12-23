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
# @Desc      :   Security test: security advisories are selectable via dnf updateinfo list security (no upgrade performed)
# @TC        :   TC-SEC-VM-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_vuln_management_04_security_advisories"

# 只解析、不升级：全程没有 dnf upgrade/update/install 动作（装 dnf-plugins-core 除外，
# 它只是提供 updateinfo 子命令的插件，不改被测系统的包版本分布）。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sec_rc=0
    timeout 240 dnf updateinfo list security >"${TEST_DIR}/security.txt" 2>"${TEST_DIR}/security.err" || sec_rc=$?
    if [ "${sec_rc}" -ne 0 ] || [ ! -s "${TEST_DIR}/security.txt" ]; then
        install_rc=0
        (DNF_INSTALL "dnf-plugins-core") || install_rc=$?
        LOG_WARN "dnf updateinfo list security rc=${sec_rc}, 已尝试安装 dnf-plugins-core (rc=${install_rc})"
        sec_rc=0
        timeout 240 dnf updateinfo list security >"${TEST_DIR}/security.txt" 2>"${TEST_DIR}/security.err" || sec_rc=$?
    fi

    sec_lines=$(awk 'NF >= 2 && $0 !~ /^Last metadata expiration/ { n++ } END { print n + 0 }' "${TEST_DIR}/security.txt" 2>/dev/null)

    # 对照组：不加过滤的 --available 清单。用来区分"仓库里压根没有公告"与
    # "有公告但安全公告一条都选不出来（updateinfo 分类坏了）"。
    avail_rc=0
    timeout 240 dnf updateinfo list --available >"${TEST_DIR}/available.txt" 2>"${TEST_DIR}/available.err" || avail_rc=$?
    avail_lines=$(awk 'NF >= 2 && $0 !~ /^Last metadata expiration/ { n++ } END { print n + 0 }' "${TEST_DIR}/available.txt" 2>/dev/null)
    LOG_INFO "dnf updateinfo list security rc=${sec_rc} 安全公告行=${sec_lines}; 对照 dnf updateinfo list --available rc=${avail_rc} 公告行=${avail_lines}"

    result=1
    detail="结论不成立"
    if [ "${sec_rc}" -ne 0 ]; then
        detail="dnf updateinfo list security 失败 (rc=${sec_rc}), stderr='$(tr '\n' ' ' <"${TEST_DIR}/security.err" | head -c 300)'"
    elif [ "${sec_lines}" -gt 0 ]; then
        result=0
        detail="可解析出 ${sec_lines} 条安全公告"
    elif [ "${avail_rc}" -ne 0 ]; then
        detail="安全公告为空且对照组 dnf updateinfo list --available 也失败 (rc=${avail_rc})，无法区分'无公告'与'元数据坏'"
    elif [ "${avail_lines}" -eq 0 ]; then
        result=0
        detail="仓库里没有任何可用公告（对照清单也为空），'安全公告列表可解析'成立"
    else
        detail="有 ${avail_lines} 条可用公告但 security 过滤一条都选不出来（updateinfo 安全分类不可用）"
    fi

    echo "object=security-advisories expected=parseable actual-security-rc=${sec_rc} actual-security-lines=${sec_lines} actual-all-lines=${avail_lines} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 dnf updateinfo list security 能解析出安全公告列表 (只解析不升级): 实测 security rc=${sec_rc} 安全公告行=${sec_lines}, 对照 --available rc=${avail_rc} 公告行=${avail_lines}, 判定='${detail}'; security 输出前 5 行: $(head -n 5 "${TEST_DIR}/security.txt" | tr '\n' '|' | head -c 400)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
