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
# @Desc   : ns-unshare 04: a SysV semaphore set created in an IPC namespace stays out of the host
# @TC     : TC-FT-NS-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_04"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools unshare ipcmk
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    host_before=$(w5_sysvipc_lines sem)
    inside_count=$(unshare --ipc --fork bash -c 'ipcmk -S 1 >/dev/null; { read -r _; wc -l; } < /proc/sysvipc/sem' 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    host_after=$(w5_sysvipc_lines sem)
    unchanged="no"
    [ "${host_before}" = "${host_after}" ] && unchanged="yes"
    LOG_INFO "host_before=${host_before} host_after=${host_after} inside_semaphores=${inside_count:-<none>} inner_rc=${inner_rc} in_err='$(w5_evidence "${TEST_DIR}/in.err")'"

    assert_eq "inner_rc=${inner_rc} inside_semaphore_count=${inside_count:-<none>} host_count_unchanged=${unchanged}" \
        "inner_rc=0 inside_semaphore_count=1 host_count_unchanged=yes" \
        "a semaphore set created in an IPC namespace must be counted only inside that namespace"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
