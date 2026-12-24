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
# @Desc   : ns-unshare 15: a cgroup namespace shows the namespace root as 0::/ at its own root
# @TC     : TC-FT-NS-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_15"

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

    host_line=$(cat /proc/self/cgroup 2>/dev/null | head -n 1)
    inside=$(unshare --cgroup --fork bash -c 'cat /proc/self/cgroup' 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    inside_line=$(printf '%s\n' "${inside}" | grep -v '^$' | head -n 1)
    at_root="no"
    [ "${inside_line}" = "0::/" ] && at_root="yes"
    LOG_INFO "host_cgroup='${host_line}' inner_rc=${inner_rc} ns_cgroup='${inside_line}' in_err='$(w5_evidence "${TEST_DIR}/in.err")'"

    assert_eq "inner_rc=${inner_rc} ns_cgroup_path='${inside_line}'" \
        "inner_rc=0 ns_cgroup_path='0::/'" \
        "inside a cgroup namespace the view must be rooted at 0::/ (host shows '${host_line}')"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
