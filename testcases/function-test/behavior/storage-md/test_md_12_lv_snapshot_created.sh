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
# @Desc   : storage-md 12: lvcreate -s produces a snapshot whose attr type is s and origin is recorded
# @TC     : TC-FT-MD-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_12"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if ! snapshot_mounts; then
        LOG_ERROR "Precondition failed: cannot snapshot the mount table"
        exit 1
    fi
    w5_lvm_setup 256M
    w5_lv_create origin 32M
    w5_require_tools mkfs.ext4
    mkfs.ext4 -q "/dev/${W5_VG}/origin" >"${TEST_DIR}/mkfs.log" 2>&1 || {
        LOG_ERROR "Precondition failed: mkfs.ext4 on ${W5_VG}/origin failed: $(w5_evidence "${TEST_DIR}/mkfs.log")"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    lvcreate -y -s "/dev/${W5_VG}/origin" -n snap -L 8M >"${TEST_DIR}/snap.log" 2>&1
    snap_rc=$?
    attr=$(w5_lv_attr snap)
    attr_type=$(printf '%s' "${attr}" | cut -c1)
    attr_state=$(printf '%s' "${attr}" | cut -c5)
    origin_name=$(lvs --noheadings -o origin "${W5_VG}/snap" 2>/dev/null | tr -d ' ')
    size=$(lvs --noheadings -o lv_size --units m "${W5_VG}/snap" 2>/dev/null | tr -d ' ')
    LOG_INFO "snap_rc=${snap_rc} attr='${attr}' attr_type=${attr_type} attr_state=${attr_state} origin='${origin_name}' size='${size}' snap_log='$(w5_evidence "${TEST_DIR}/snap.log")'"

    assert_eq "snap_rc=${snap_rc} attr_type=${attr_type} attr_state=${attr_state} origin='${origin_name}'" \
        "snap_rc=0 attr_type=s attr_state=a origin='origin'" \
        "lvcreate -s must create an active snapshot (attr type s) that records its origin LV"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_lvm_teardown
    restore_mounts
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
