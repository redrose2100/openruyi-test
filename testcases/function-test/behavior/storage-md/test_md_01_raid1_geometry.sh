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
# @Desc   : storage-md 01: a fresh RAID1 exposes level raid1 with two members and degraded 0
# @TC     : TC-FT-MD-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_01"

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

    level=$(w5_md_field level)
    raid_disks=$(w5_md_field raid_disks)
    degraded=$(w5_md_field degraded)
    state_line=$(w5_md_state)
    LOG_INFO "md=${W5_MD} level='${level}' raid_disks='${raid_disks}' degraded='${degraded}' mdstat='${state_line}'"

    assert_eq "level='${level}' raid_disks='${raid_disks}' degraded='${degraded}'" \
        "level='raid1' raid_disks='2' degraded='0'" \
        "mdadm --create --level=raid1 -n 2 must yield a healthy two-member raid1 in sysfs"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_md_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
