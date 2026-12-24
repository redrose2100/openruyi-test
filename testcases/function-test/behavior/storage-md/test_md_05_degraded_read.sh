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
# @Desc   : storage-md 05: a degraded raid1 still returns the data written before the failure
# @TC     : TC-FT-MD-05

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_05"
PATTERN="w5-degraded-read-abcdef"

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

    w5_md_write_pattern "${PATTERN}"
    sync
    before=$(w5_md_read_pattern "${#PATTERN}")
    mdadm --fail "${W5_MD}" "${W5_LOOPS[1]}" >"${TEST_DIR}/fail.log" 2>&1
    fail_rc=$?
    sleep 1
    degraded=$(w5_md_field degraded)
    after=$(w5_md_read_pattern "${#PATTERN}")
    read_rc=$?
    LOG_INFO "fail_rc=${fail_rc} degraded='${degraded}' before='${before}' after='${after}' read_rc=${read_rc}"

    assert_eq "fail_rc=${fail_rc} degraded='${degraded}' read_rc=${read_rc} payload_preserved=$([ "${after}" = "${PATTERN}" ] && echo yes || echo no)" \
        "fail_rc=0 degraded='1' read_rc=0 payload_preserved=yes" \
        "with one mirror lost the array must keep serving the exact bytes it stored before the failure"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_md_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
