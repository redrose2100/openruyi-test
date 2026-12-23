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
# @Desc      :   Security test: every /etc/shadow line has exactly 9 colon-separated fields
# @TC        :   TC-SEC-AI-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/security_account_identity_10_shadow_field_count"

# 判据：shadow(5) 每行 9 个字段
#   name:password:lastchange:min:max:warn:inactive:expire:reserved
# 少一列意味着某个老化/失效字段被挤到了错误位置，passwd/chage 会按错位语义读写；
# 多一列（常见于手写脚本多打了一个冒号）同样让字段语义漂移。两者都判红。
# 同时要求行数 >= 1：空文件或全部内容被当作注释时会得到"0 行违规"，那是解析塌缩。
function bad_shadow_lines() {
    local shadow_file=$1
    timeout 20 awk -F: '
        /^[[:space:]]*$/ { next }
        NF != 9 { printf "line %d fields=%d content=%s\n", NR, NF, substr($0, 1, 120) }
    ' "${shadow_file}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读 /etc/shadow (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if [ ! -r /etc/shadow ]; then
        LOG_ERROR "前置校验失败: /etc/shadow 不可读 (期望 -r /etc/shadow 成立, 实测不可读)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 20 awk '/^[[:space:]]*$/ { next } { n++ } END { print n + 0 }' /etc/shadow >"${TEST_DIR}/linecount"
    total_lines=$(timeout 10 awk '{ print $1 }' "${TEST_DIR}/linecount")
    bad_shadow_lines /etc/shadow >"${TEST_DIR}/bad.list"
    bad_count=$(timeout 10 wc -l <"${TEST_DIR}/bad.list")
    LOG_INFO "/etc/shadow 共 ${total_lines} 行, 字段数不为 9 的行 ${bad_count} 行"
    if [ "${bad_count}" -gt 0 ]; then
        LOG_INFO "字段数异常的行:"$'\n'"$(timeout 10 head -n 20 <"${TEST_DIR}/bad.list")"
    fi

    verdict=0
    [ "${bad_count}" -eq 0 ] || verdict=1
    [ "${total_lines:-0}" -ge 1 ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=/etc/shadow 每行字段数 expected 全部 9 且总行数 >=1 actual 异常 ${bad_count} 行(总行数 ${total_lines:-0}): $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/bad.list" | head -c 600)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
