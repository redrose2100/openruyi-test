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
# @Desc      :   Security test: updateinfo metadata is present and yields a machine-parseable advisory list
# @TC        :   TC-SEC-VM-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_vuln_management_02_updateinfo"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    run_updateinfo() {
        local out=$1
        local rc=0
        timeout 240 dnf updateinfo list --available >"${out}" 2>"${out}.err" || rc=$?
        return "${rc}"
    }

    upd_rc=0
    run_updateinfo "${TEST_DIR}/updateinfo.txt" || upd_rc=$?
    if [ "${upd_rc}" -ne 0 ] || [ ! -s "${TEST_DIR}/updateinfo.txt" ]; then
        # updateinfo 由 dnf-plugins-core 提供；缺失先装再判。
        install_rc=0
        (DNF_INSTALL "dnf-plugins-core") || install_rc=$?
        LOG_WARN "dnf updateinfo list --available rc=${upd_rc}, 已尝试安装 dnf-plugins-core (rc=${install_rc})"
        upd_rc=0
        run_updateinfo "${TEST_DIR}/updateinfo.txt" || upd_rc=$?
    fi

    # 结构化判定：每一条公告行形如 "<ADVISORY_ID>/<NEVRA>  <type>"（dnf5/new dnf）
    # 或 "<type>  <NEVRA>  <ADVISORY_ID>"（旧 dnf）。这里只要求"像公告行"的行存在：
    # 至少两列，且不是 "Last metadata expiration check" 这类表头/提示行。
    advisory_lines=$(awk 'NF >= 2 && $0 !~ /^Last metadata expiration/ { n++ } END { print n + 0 }' "${TEST_DIR}/updateinfo.txt" 2>/dev/null)
    hints=$(grep -cE '^Last metadata expiration' "${TEST_DIR}/updateinfo.txt" 2>/dev/null || true)
    LOG_INFO "dnf updateinfo list --available rc=${upd_rc}, 公告行=${advisory_lines}, 提示行=${hints}, 输出前 5 行: $(head -n 5 "${TEST_DIR}/updateinfo.txt" | tr '\n' '|' | head -c 500)"

    # repomd 里是否声明了 updateinfo 元数据（只作证据，缓存可能在也可能不在）。
    repomd_hits=$(grep -rl 'type="updateinfo"' /var/cache/dnf 2>/dev/null | head -n 3 | tr '\n' ' ')

    result=1
    detail="结论不成立"
    if [ "${upd_rc}" -ne 0 ]; then
        detail="dnf updateinfo list --available 失败 (rc=${upd_rc}), stderr='$(tr '\n' ' ' <"${TEST_DIR}/updateinfo.txt.err" | head -c 300)'"
    elif [ "${advisory_lines}" -eq 0 ]; then
        detail="updateinfo 元数据为空或缺失 (输出里没有一条公告行), 原始输出='$(tr '\n' '|' <"${TEST_DIR}/updateinfo.txt" | head -c 300)'"
    else
        result=0
        detail="updateinfo 元数据存在且可解析，公告行 ${advisory_lines} 条"
    fi

    echo "object=updateinfo-metadata expected=parseable-and-non-empty actual-rc=${upd_rc} actual-lines=${advisory_lines} repomd='${repomd_hits}' detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 updateinfo 元数据存在且可解析 (dnf updateinfo list --available rc=0 且至少 1 条公告行), 实测 rc=${upd_rc} 公告行=${advisory_lines}, repomd 声明 updateinfo 的缓存文件: ${repomd_hits:-<无缓存>}, 判定='${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
