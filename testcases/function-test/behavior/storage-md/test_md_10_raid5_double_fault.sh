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
# @Desc   : storage-md 10: RAID5 with two of three members failed must refuse reads instead of lying
# @TC     : TC-FT-MD-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_10"
PATTERN="w5-raid5-double-fault-13"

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
    mdadm --fail "${W5_MD}" "${W5_LOOPS[1]}" >/dev/null 2>&1
    first_fail_rc=$?
    sleep 1
    mdadm --fail "${W5_MD}" "${W5_LOOPS[2]}" >/dev/null 2>&1
    second_fail_rc=$?
    sleep 1
    payload=$(w5_md_read_pattern "${#PATTERN}" 2>/dev/null)
    read_rc=$?
    payload_empty="no"
    [ -z "${payload}" ] && payload_empty="yes"
    LOG_INFO "first_fail_rc=${first_fail_rc} second_fail_rc=${second_fail_rc} read_rc=${read_rc} payload_empty=${payload_empty} mdstat='$(w5_md_state)'"

    assert_eq "first_fail_rc=${first_fail_rc} second_fail_rc=${second_fail_rc} read_rc_nonzero=$([ "${read_rc}" -ne 0 ] && echo yes || echo no) payload_empty=${payload_empty}" \
        "first_fail_rc=0 second_fail_rc=0 read_rc_nonzero=yes payload_empty=yes" \
        "losing two RAID5 members must make reads fail (no silent zero/garbage payload)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_md_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
