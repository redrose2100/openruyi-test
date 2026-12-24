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
# @Desc   : ns-unshare 11: /proc/self/ns/net points at a different namespace inside unshare --net
# @TC     : TC-FT-NS-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_11"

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

    host_net=$(w5_ns_inode net)
    inside_net=$(unshare --net --fork readlink /proc/self/ns/net 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    host_uts=$(w5_ns_inode uts)
    inside_uts=$(unshare --net --fork readlink /proc/self/ns/uts 2>/dev/null)
    net_differs="no"
    [ -n "${host_net}" ] && [ -n "${inside_net}" ] && [ "${host_net}" != "${inside_net}" ] && net_differs="yes"
    uts_same="no"
    [ -n "${inside_uts}" ] && [ "${host_uts}" = "${inside_uts}" ] && uts_same="yes"
    LOG_INFO "host_net='${host_net}' inside_net='${inside_net}' host_uts='${host_uts}' inside_uts='${inside_uts}' inner_rc=${inner_rc}"

    assert_eq "net_inode_differs=${net_differs} uts_inode_shared=${uts_same}" \
        "net_inode_differs=yes uts_inode_shared=yes" \
        "unshare --net must create a new net namespace while the UTS namespace stays the host's"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
