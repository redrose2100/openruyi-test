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
# @Desc      :   Security test: every /etc/sudoers.d drop-in is mode 0440 root:root and none is world-writable
# @TC        :   TC-SEC-APR-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_auth_privilege_03_sudoers_d_mode"

# 判据：drop-in 的生效属性逐个 stat：mode 必须 0440、属主 root:root。
# 0440 本身不含 w 位，所以"无 world-writable"这一条被同一条断言覆盖；
# 单独再列一遍会让同一个对象出两条判定，与"一例一检查点"冲突。
# 目录不存在或为空都算 0 个文件（发行版不用 drop-in 是合法形态）。
function bad_dropins() {
    local dir=$1
    local f mode owner
    for f in "${dir}"/*; do
        [ -f "${f}" ] || continue
        mode=$(timeout 20 stat -c '%a' "${f}" 2>/dev/null)
        owner=$(timeout 20 stat -c '%U:%G' "${f}" 2>/dev/null)
        if [ "${mode}" != "440" ] || [ "${owner}" != "root:root" ]; then
            printf '%s mode=%s owner=%s\n' "${f}" "${mode:-<stat失败>}" "${owner:-<stat失败>}"
        fi
    done
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读 sudoers.d 属性 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if [ -d /etc/sudoers.d ]; then
        bad_dropins /etc/sudoers.d >"${TEST_DIR}/bad.list"
        bad_count=$(timeout 10 wc -l <"${TEST_DIR}/bad.list")
        total=$(timeout 20 find /etc/sudoers.d -maxdepth 1 -type f 2>/dev/null | timeout 10 wc -l)
    else
        : >"${TEST_DIR}/bad.list"
        bad_count=0
        total=0
        LOG_WARN "/etc/sudoers.d 不存在，按 0 个 drop-in 处理 (期望目录存在或该发行版不使用 drop-in)"
    fi
    LOG_INFO "drop-in 文件 ${total} 个, 属性不符 ${bad_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/bad.list")"

    test "${bad_count}" -eq 0
    CHECK_RESULT $? 0 0 "object=/etc/sudoers.d/* 的文件属性 expected 每个 mode=440 owner=root:root actual ${bad_count}/${total} 个不符: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/bad.list")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
