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
# @Desc   : storage-md 19: lvs reports the requested 8M size for the snapshot LV
# @TC     : TC-FT-MD-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_md_19"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools mkfs.ext4
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_lvm_setup 256M
    w5_lv_create origin 32M
    mkfs.ext4 -q "/dev/${W5_VG}/origin" >"${TEST_DIR}/mkfs.log" 2>&1 || {
        LOG_ERROR "Precondition failed: mkfs.ext4 failed: $(w5_evidence "${TEST_DIR}/mkfs.log")"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    lvcreate -y -s "/dev/${W5_VG}/origin" -n snap -L 8M >"${TEST_DIR}/snap.log" 2>&1
    snap_rc=$?
    size=$(lvs --noheadings --nosuffix --units m -o lv_size "${W5_VG}/snap" 2>/dev/null | tr -d ' ')
    origin_size=$(lvs --noheadings --nosuffix --units m -o lv_size "${W5_VG}/origin" 2>/dev/null | tr -d ' ')
    LOG_INFO "snap_rc=${snap_rc} snapshot_size_m='${size}' origin_size_m='${origin_size}'"

    assert_eq "snap_rc=${snap_rc} snapshot_size_m='${size}' origin_size_m='${origin_size}'" \
        "snap_rc=0 snapshot_size_m='8.00' origin_size_m='32.00'" \
        "-L 8M for the snapshot must be reported as exactly 8.00m, independent of the 32M origin"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_lvm_teardown
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
