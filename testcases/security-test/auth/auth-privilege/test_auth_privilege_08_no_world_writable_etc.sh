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
# @Desc      :   Security test: no directory under /etc is world-writable (no sticky exception)
# @TC        :   TC-SEC-APR-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_auth_privilege_08_no_world_writable_etc"

# 判据：find /etc -xdev -type d -perm -0002 必须为空。
# 带 sticky 的 world-writable 目录（1777）在 /etc 下同样判红：sticky 只防"删他人文件"，
# 不防"新建/替换配置片段"（sudoers.d、cron.d 这类 include 目录被塞文件即为提权）。
# -xdev 防止把挂载在 /etc 下的其他文件系统算进来。
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 遍历 /etc (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if [ ! -d /etc ]; then
        LOG_ERROR "前置校验失败: /etc 不存在 (期望目录存在, 实测缺失)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 90 find /etc -xdev -type d -perm -0002 >"${TEST_DIR}/ww.list" 2>"${TEST_DIR}/find.err"
    find_rc=$?
    if [ "${find_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: find /etc 失败 (期望 rc=0, 实测 rc=${find_rc}) stderr='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/find.err")'"
        exit 1
    fi
    ww_count=$(timeout 10 wc -l <"${TEST_DIR}/ww.list")
    # 正对照：/etc 下必须扫到目录，否则 find 条件写错时"0 个"没有意义。
    dir_total=$(timeout 90 find /etc -xdev -type d 2>/dev/null | timeout 20 wc -l)
    LOG_INFO "/etc 下目录 ${dir_total} 个, world-writable ${ww_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/ww.list")"

    verdict=0
    [ "${ww_count}" -eq 0 ] || verdict=1
    [ "${dir_total}" -ge 1 ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=/etc 下的 world-writable 目录 expected 0 个 actual ${ww_count} 个(扫描目录 ${dir_total} 个): $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/ww.list")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
