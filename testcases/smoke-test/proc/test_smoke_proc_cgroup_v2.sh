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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: cgroup v2 is the mounted hierarchy and exposes controllers
# @TC        :   TC-SMOKE-PROC-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_cgroup_v2"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    fstype=$(stat -f -c '%T' /sys/fs/cgroup 2>"${TEST_DIR}/stat.err")
    stat_rc=$?
    controllers=$(tr ' ' '\n' <"/sys/fs/cgroup/cgroup.controllers" 2>/dev/null | grep -c .)
    # 容器与资源限制都依赖 cgroup2 统一层级；fstype 不是 cgroup2fs 说明跑的是 v1。
    test "${stat_rc}" -eq 0 && test "${fstype}" = "cgroup2fs" && test "${controllers}" -ge 1
    CHECK_RESULT $? 0 0 "cgroup 应挂载为 cgroup2fs 且 cgroup.controllers 非空, 实际: stat_rc=${stat_rc} fstype='${fstype}' controllers=${controllers} list='$(tr '\n' ' ' <"/sys/fs/cgroup/cgroup.controllers" 2>/dev/null)' stderr='$(tr '\n' '|' <"${TEST_DIR}/stat.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
