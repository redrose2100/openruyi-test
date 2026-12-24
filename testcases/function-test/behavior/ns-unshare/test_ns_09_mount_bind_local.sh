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
# @Desc   : ns-unshare 09: a bind mount inside the mount namespace is not visible on the host
# @TC     : TC-FT-NS-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_09"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools unshare mount findmnt
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'bind-payload\n' >"${TEST_DIR}/src"
    printf 'destination\n' >"${TEST_DIR}/dst"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    inside=$(unshare --mount --fork bash -c "mount --bind '${TEST_DIR}/src' '${TEST_DIR}/dst' && cat '${TEST_DIR}/dst'" 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    host_target=$(findmnt -no TARGET "${TEST_DIR}/dst" 2>/dev/null)
    host_visible="yes"
    [ -z "${host_target}" ] && host_visible="no"
    host_content=$(cat "${TEST_DIR}/dst" 2>/dev/null)
    LOG_INFO "inner_rc=${inner_rc} inside_content='${inside}' host_mount_target='${host_target}' host_content='${host_content}' in_err='$(w5_evidence "${TEST_DIR}/in.err")'"

    assert_eq "inner_rc=${inner_rc} inside_content='${inside}' bind_visible_on_host=${host_visible} host_content='${host_content}'" \
        "inner_rc=0 inside_content='bind-payload' bind_visible_on_host=no host_content='destination'" \
        "the bind mount must change only the namespace view: inside shows the source, the host keeps its own file"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
