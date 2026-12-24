#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : ns-unshare 19: the sysctl user.max_user_namespaces is enabled and consistent
# @TC     : TC-FT-NS-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_19"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    max_ns=$(cat /proc/sys/user/max_user_namespaces 2>"${TEST_DIR}/max.err")
    max_pid=$(cat /proc/sys/user/max_pid_namespaces 2>/dev/null)
    max_net=$(cat /proc/sys/user/max_net_namespaces 2>/dev/null)
    if [ -z "${max_ns}" ]; then
        LOG_ERROR "Precondition failed: /proc/sys/user/max_user_namespaces unreadable: $(w5_evidence "${TEST_DIR}/max.err")"
        exit 1
    fi
    enabled="no"
    [ "${max_ns}" -gt 0 ] 2>/dev/null && enabled="yes"
    others="no"
    [ -n "${max_pid}" ] && [ "${max_pid}" -gt 0 ] 2>/dev/null && [ -n "${max_net}" ] && [ "${max_net}" -gt 0 ] 2>/dev/null && others="yes"
    LOG_INFO "max_user_namespaces=${max_ns} max_pid_namespaces=${max_pid} max_net_namespaces=${max_net}"

    assert_eq "user_namespaces_enabled=${enabled} pid_net_namespaces_enabled=${others}" \
        "user_namespaces_enabled=yes pid_net_namespaces_enabled=yes" \
        "unprivileged user namespaces must stay enabled (containers need them) alongside pid/net namespaces"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
