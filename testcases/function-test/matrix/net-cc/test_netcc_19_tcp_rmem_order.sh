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
# @Desc   : net-cc 19: net.ipv4.tcp_rmem keeps the documented min <= default <= max order
# @TC     : TC-FT-NETCC-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_netcc_19"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rmem=$(cat /proc/sys/net/ipv4/tcp_rmem 2>"${TEST_DIR}/cat.err")
    read -r rmin rdefault rmax <<<"${rmem}"
    ordered="no"
    positive="no"
    if [ -n "${rmin}" ] && [ -n "${rdefault}" ] && [ -n "${rmax}" ] &&
        [ "${rmin}" -gt 0 ] && [ "${rmin}" -le "${rdefault}" ] && [ "${rdefault}" -le "${rmax}" ]; then
        ordered="yes"
        positive="yes"
    fi
    LOG_INFO "tcp_rmem='${rmem}' min=${rmin:-<none>} default=${rdefault:-<none>} max=${rmax:-<none>} cat_err='$(w5_evidence "${TEST_DIR}/cat.err")'"

    assert_eq "positive_and_ordered=${ordered}" \
        "positive_and_ordered=yes" \
        "the tcp_rmem triple must be three positive numbers in min<=default<=max order"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
