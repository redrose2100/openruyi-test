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
# @Desc   : storage-md 04: failing one member marks the raid1 degraded and shows the [U_] state
# @TC     : TC-FT-MD-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_04"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_loops 2 64M
    w5_md_create raid1 "${W5_LOOPS[@]}"
    if ! w5_md_wait_sync 150; then
        LOG_ERROR "Precondition failed: RAID1 initial sync did not finish: state='$(w5_md_state)'"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mdadm --fail "${W5_MD}" "${W5_LOOPS[0]}" >"${TEST_DIR}/fail.log" 2>&1
    fail_rc=$?
    tries=50
    degraded=$(w5_md_field degraded)
    while [ "${tries}" -gt 0 ] && [ "${degraded}" != "1" ]; do
        sleep 0.2
        degraded=$(w5_md_field degraded)
        tries=$((tries - 1))
    done
    state_line=$(w5_md_state)
    faulty="no"
    printf '%s\n' "${state_line}" | grep -q '\[U_\]' && faulty="yes"
    LOG_INFO "fail_rc=${fail_rc} degraded='${degraded}' mdstat='${state_line}' fail_log='$(w5_evidence "${TEST_DIR}/fail.log")'"

    assert_eq "fail_rc=${fail_rc} degraded='${degraded}' state_u_=${faulty}" \
        "fail_rc=0 degraded='1' state_u_=yes" \
        "mdadm --fail on one member must set degraded=1 and mark the slot [U_] in /proc/mdstat"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_md_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
