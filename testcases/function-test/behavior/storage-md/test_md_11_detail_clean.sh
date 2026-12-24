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
# @Desc   : storage-md 11: mdadm --detail reports the healthy array as clean
# @TC     : TC-FT-MD-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_11"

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

    mdadm --detail "${W5_MD}" >"${TEST_DIR}/detail.log" 2>&1
    detail_rc=$?
    state_value=$(sed -n 's/^ *State : *//p' "${TEST_DIR}/detail.log" | head -n 1)
    clean="no"
    printf '%s\n' "${state_value}" | grep -q 'clean' && clean="yes"
    raid_level=$(sed -n 's/^ *Raid Level : *//p' "${TEST_DIR}/detail.log" | head -n 1)
    LOG_INFO "detail_rc=${detail_rc} State='${state_value}' RaidLevel='${raid_level}' detail='$(w5_evidence "${TEST_DIR}/detail.log")'"

    assert_eq "detail_rc=${detail_rc} state_clean=${clean} raid_level='${raid_level:-<none>}'" \
        "detail_rc=0 state_clean=yes raid_level='raid1'" \
        "mdadm --detail must report State: clean and Raid Level: raid1 for the freshly synced array"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_md_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
