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
# @Desc      :   只读诊断探针：把 postgresql-server 的 /run/postgresql 目录缺失疑点
#                与 geneve 模块可用性一次性取回机上事实。不装包、不 initdb、不启动
#                服务、不写文件；输出只是证据，不做任何产品断言。
# @TC        :   TC-DIAG-PG-DIR
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    local probe_done=0

    LOG_INFO "PGPROBE dirs $(ls -ld /run/postgresql /var/run/postgresql 2>&1 | tr '\n' ' ')"
    probe_done=$((probe_done + 1))
    LOG_INFO "PGPROBE files $(rpm -ql postgresql-server 2>&1 | grep -E 'tmpfiles\.d/|postgresql\.conf$' | tr '\n' ' ')"
    probe_done=$((probe_done + 1))
    LOG_INFO "PGPROBE proc $(rpm -q --scripts postgresql-server 2>&1 | grep -i tmpfiles | tr '\n' ' ')"
    probe_done=$((probe_done + 1))
    LOG_INFO "PGPROBE cat $(systemd-tmpfiles --cat-config 2>/dev/null | grep -n pgsql | tr '\n' ' ')"
    probe_done=$((probe_done + 1))
    LOG_INFO "PGPROBE stat $(stat -c '%n %U:%G %a' /var/lib/pgsql 2>&1 | tr '\n' ' ')"
    probe_done=$((probe_done + 1))
    LOG_INFO "PGPROBE geneve $(modinfo geneve 2>&1 | head -3 | tr '\n' ' ')"
    probe_done=$((probe_done + 1))

    # 判据只有一条：六行探针都打出来了。内容本身是证据，不是断言。
    test "${probe_done}" -eq 6
    CHECK_RESULT $? 0 0 "probe loop did not finish (${probe_done}/6)"
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
