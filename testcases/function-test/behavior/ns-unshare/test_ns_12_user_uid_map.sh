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
# @Desc   : ns-unshare 12: --map-root-user maps exactly one outer uid onto uid 0 inside
# @TC     : TC-FT-NS-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_12"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools unshare awk
    w5_user_ns_required
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    outer_uid=$(id -u)
    inside_uid=$(unshare --user --map-root-user bash -c 'id -u' 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    uid_map=$(unshare --user --map-root-user cat /proc/self/uid_map 2>/dev/null | awk 'NF {print $1, $2, $3; exit}')
    LOG_INFO "outer_uid=${outer_uid} inner_rc=${inner_rc} inside_uid='${inside_uid}' uid_map='${uid_map}' in_err='$(w5_evidence "${TEST_DIR}/in.err")'"

    assert_eq "inner_rc=${inner_rc} inside_uid='${inside_uid}' uid_map='${uid_map}'" \
        "inner_rc=0 inside_uid='0' uid_map='0 ${outer_uid} 1'" \
        "the user namespace must map only the caller's uid (${outer_uid}) to 0, no wider range"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
