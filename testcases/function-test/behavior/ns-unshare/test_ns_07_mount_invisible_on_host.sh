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
# @Desc   : ns-unshare 07: a tmpfs mounted inside a mount namespace is invisible to the host
# @TC     : TC-FT-NS-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_07"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools unshare mount findmnt
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/mnt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    inside=$(unshare --mount --fork bash -c "mount -t tmpfs tmpfs '${TEST_DIR}/mnt' && findmnt -no TARGET '${TEST_DIR}/mnt'" 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    host_target=$(findmnt -no TARGET "${TEST_DIR}/mnt" 2>/dev/null)
    host_mounted="yes"
    [ -z "${host_target}" ] && host_mounted="no"
    LOG_INFO "inner_rc=${inner_rc} inside_target='${inside}' host_target='${host_target}' in_err='$(w5_evidence "${TEST_DIR}/in.err")'"

    assert_eq "inner_rc=${inner_rc} visible_inside='${inside}' visible_on_host=${host_mounted}" \
        "inner_rc=0 visible_inside='${TEST_DIR}/mnt' visible_on_host=no" \
        "the tmpfs must exist only inside the mount namespace; the host mount table must stay unchanged"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
