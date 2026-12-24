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
# @Desc   : ns-unshare 06: /proc inside a PID namespace does not list the host processes
# @TC     : TC-FT-NS-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_06"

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

    host_count=$(ls -d /proc/[0-9]* 2>/dev/null | wc -l)
    inside_count=$(unshare --pid --fork bash -c 'ls -d /proc/[0-9]* 2>/dev/null | wc -l' 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    smaller="no"
    [ -n "${inside_count}" ] && [ "${inside_count}" -ge 1 ] 2>/dev/null && [ "${inside_count}" -lt "${host_count}" ] && smaller="yes"
    LOG_INFO "host_proc_entries=${host_count} ns_proc_entries=${inside_count:-<none>} inner_rc=${inner_rc} in_err='$(w5_evidence "${TEST_DIR}/in.err")'"

    assert_eq "inner_rc=${inner_rc} ns_proc_entries_smaller_than_host=${smaller}" \
        "inner_rc=0 ns_proc_entries_smaller_than_host=yes" \
        "a PID namespace must expose only its own processes: /proc entries inside must be fewer than the host's ${host_count}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
