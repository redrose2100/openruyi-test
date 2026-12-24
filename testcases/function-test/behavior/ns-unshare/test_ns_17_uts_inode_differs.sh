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
# @Desc   : ns-unshare 17: unshare --uts changes the uts inode and leaves every other inode shared
# @TC     : TC-FT-NS-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_17"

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

    host_uts=$(w5_ns_inode uts)
    inside_uts=$(unshare --uts --fork readlink /proc/self/ns/uts 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    inside_ipc=$(unshare --uts --fork readlink /proc/self/ns/ipc 2>/dev/null)
    host_ipc=$(w5_ns_inode ipc)
    uts_differs="no"
    [ -n "${host_uts}" ] && [ -n "${inside_uts}" ] && [ "${host_uts}" != "${inside_uts}" ] && uts_differs="yes"
    ipc_shared="no"
    [ -n "${inside_ipc}" ] && [ "${host_ipc}" = "${inside_ipc}" ] && ipc_shared="yes"
    LOG_INFO "host_uts='${host_uts}' inside_uts='${inside_uts}' host_ipc='${host_ipc}' inside_ipc='${inside_ipc}' inner_rc=${inner_rc}"

    assert_eq "uts_inode_differs=${uts_differs} ipc_inode_shared=${ipc_shared}" \
        "uts_inode_differs=yes ipc_inode_shared=yes" \
        "unshare --uts must only replace the UTS namespace; the IPC namespace must still be the host's"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
