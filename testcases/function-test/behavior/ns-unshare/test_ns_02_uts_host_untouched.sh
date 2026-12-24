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
# @Desc   : ns-unshare 02: the UTS namespace keeps the host hostname untouched
# @TC     : TC-FT-NS-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_02"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools unshare hostname
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before=$(hostname 2>/dev/null)
    inner=$(unshare --uts --fork bash -c 'hostname w5uts02 && hostname' 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    after=$(hostname 2>/dev/null)
    unchanged="no"
    [ -n "${before}" ] && [ "${before}" = "${after}" ] && unchanged="yes"
    not_leaked="no"
    [ "${after}" != "w5uts02" ] && not_leaked="yes"
    LOG_INFO "before='${before}' inner='${inner}' inner_rc=${inner_rc} after='${after}'"

    assert_eq "inner_rc=${inner_rc} host_hostname_unchanged=${unchanged} namespace_name_not_leaked=${not_leaked}" \
        "inner_rc=0 host_hostname_unchanged=yes namespace_name_not_leaked=yes" \
        "changing the hostname inside a UTS namespace must not affect the host's hostname"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
