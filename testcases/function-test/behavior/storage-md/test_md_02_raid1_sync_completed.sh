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
# @Desc   : storage-md 02: after the initial resync sync_completed equals sync_size
# @TC     : TC-FT-MD-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_02"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_loops 2 64M
    w5_md_create raid1 "${W5_LOOPS[@]}"
    if ! w5_md_wait_sync 150; then
        LOG_ERROR "Precondition failed: RAID1 initial sync did not finish: state='$(w5_md_state)' sync_action='$(w5_md_field sync_action)'"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    completed=$(w5_md_field sync_completed)
    done_sectors=$(printf '%s' "${completed}" | cut -d/ -f1 | tr -d ' ')
    total_sectors=$(printf '%s' "${completed}" | cut -d/ -f2 | tr -d ' ')
    equal="no"
    [ -n "${done_sectors}" ] && [ "${done_sectors}" = "${total_sectors}" ] && equal="yes"
    action=$(w5_md_field sync_action)
    LOG_INFO "sync_completed='${completed}' sync_action='${action}' state='$(w5_md_state)'"

    assert_eq "sync_completed_equal=${equal} sync_action='${action}'" \
        "sync_completed_equal=yes sync_action='idle'" \
        "a finished initial resync must report sync_completed == sync_size and sync_action idle"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_md_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
