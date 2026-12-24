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
# @Desc   : ns-unshare 10: a fresh network namespace holds only the loopback device
# @TC     : TC-FT-NS-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_10"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools unshare ip
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    host_count=$(ip -o link show 2>/dev/null | wc -l)
    inside=$(unshare --net --fork bash -c 'ip -o link show' 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    inside_count=$(printf '%s\n' "${inside}" | grep -c .)
    only_lo="no"
    [ "${inside_count}" = "1" ] && printf '%s\n' "${inside}" | grep -q ': lo:' && only_lo="yes"
    LOG_INFO "host_links=${host_count} ns_links=${inside_count} inner_rc=${inner_rc} inside='$(printf '%s' "${inside}" | tr '\n' '|')'"

    assert_eq "inner_rc=${inner_rc} ns_link_count=${inside_count} only_lo=${only_lo}" \
        "inner_rc=0 ns_link_count=1 only_lo=yes" \
        "a new network namespace must start with exactly the loopback device, independent of the host's ${host_count} links"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
