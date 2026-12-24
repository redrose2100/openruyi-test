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
# @Desc   : ns-unshare 20: a user namespace can be nested once more from inside
# @TC     : TC-FT-NS-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_ns_20"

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

    outer=$(unshare --user --map-root-user bash -c 'unshare --user --map-root-user bash -c "id -u"; unshare --user --map-root-user cat /proc/self/uid_map' 2>"${TEST_DIR}/nested.err")
    outer_rc=$?
    nested_uid=$(printf '%s\n' "${outer}" | grep -E '^[0-9]+$' | tail -n 1)
    nested_map=$(printf '%s\n' "${outer}" | grep -E '^[0-9]+[[:space:]]' | awk 'NF {print $1, $2, $3; exit}')
    nested_ok="no"
    [ "${outer_rc}" -eq 0 ] && [ "${nested_uid}" = "0" ] && nested_ok="yes"
    map_ok="no"
    [ "${nested_map}" = "0 0 1" ] && map_ok="yes"
    LOG_INFO "outer_rc=${outer_rc} nested_uid='${nested_uid}' nested_uid_map='${nested_map}' outer='$(printf '%s' "${outer}" | tr '\n' '|')' nested_err='$(w5_evidence "${TEST_DIR}/nested.err")'"

    assert_eq "outer_rc=${outer_rc} nested_uid='${nested_uid}' nested_uid_map='${nested_map}'" \
        "outer_rc=0 nested_uid='0' nested_uid_map='0 0 1'" \
        "creating a user namespace inside a user namespace must work and map 0->0->0 one-by-one"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
