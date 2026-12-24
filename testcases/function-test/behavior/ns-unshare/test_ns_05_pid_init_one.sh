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
# @Desc   : ns-unshare 05: the first process of a PID namespace is PID 1 and sees itself as such
# @TC     : TC-FT-NS-05

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_05"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools unshare
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    inside=$(unshare --pid --fork bash -c 'echo "self=$$"; echo "comm1=$(cat /proc/1/comm)"' 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    self_pid=$(printf '%s\n' "${inside}" | sed -n 's/^self=//p')
    comm1=$(printf '%s\n' "${inside}" | sed -n 's/^comm1=//p')
    host_pid1=$(cat /proc/1/comm 2>/dev/null)
    LOG_INFO "inner_rc=${inner_rc} self='${self_pid}' comm1='${comm1}' host_pid1='${host_pid1}' inside='$(printf '%s' "${inside}" | tr '\n' '|')'"

    assert_eq "inner_rc=${inner_rc} self_pid='${self_pid}' pid1_comm='${comm1}'" \
        "inner_rc=0 self_pid='1' pid1_comm='bash'" \
        "the forked child in a new PID namespace must be PID 1 there, distinct from the host's PID 1 (${host_pid1})"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
