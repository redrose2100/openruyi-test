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
# @Desc   : storage-md 09: RAID5 with one lost member still returns the stored payload
# @TC     : TC-FT-MD-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_09"
PATTERN="w5-raid5-single-fault-42"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_loops 3 64M
    w5_md_create raid5 "${W5_LOOPS[@]}"
    if ! w5_md_wait_sync 250; then
        LOG_ERROR "Precondition failed: RAID5 initial sync did not finish: state='$(w5_md_state)'"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    w5_md_write_pattern "${PATTERN}"
    sync
    mdadm --fail "${W5_MD}" "${W5_LOOPS[2]}" >"${TEST_DIR}/fail.log" 2>&1
    fail_rc=$?
    sleep 1
    degraded=$(w5_md_field degraded)
    payload=$(w5_md_read_pattern "${#PATTERN}")
    read_rc=$?
    LOG_INFO "fail_rc=${fail_rc} degraded='${degraded}' read_rc=${read_rc} payload='${payload}' mdstat='$(w5_md_state)'"

    assert_eq "fail_rc=${fail_rc} degraded='${degraded}' read_rc=${read_rc} payload_preserved=$([ "${payload}" = "${PATTERN}" ] && echo yes || echo no)" \
        "fail_rc=0 degraded='1' read_rc=0 payload_preserved=yes" \
        "RAID5 must reconstruct the payload from parity after losing exactly one member"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_md_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
