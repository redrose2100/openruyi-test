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
# @Desc   : storage-md 15: overflowing the snapshot COW area invalidates it and reads must fail
# @TC     : TC-FT-MD-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_15"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools mkfs.ext4 mount umount dd
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/origin-mnt"
    if ! snapshot_mounts; then
        LOG_ERROR "Precondition failed: cannot snapshot the mount table"
        exit 1
    fi
    w5_lvm_setup 256M
    w5_lv_create origin 64M
    mkfs.ext4 -q "/dev/${W5_VG}/origin" >"${TEST_DIR}/mkfs.log" 2>&1 || {
        LOG_ERROR "Precondition failed: mkfs.ext4 failed: $(w5_evidence "${TEST_DIR}/mkfs.log")"
        exit 1
    }
    mount "/dev/${W5_VG}/origin" "${TEST_DIR}/origin-mnt" || {
        LOG_ERROR "Precondition failed: mount origin failed"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    lvcreate -y -s "/dev/${W5_VG}/origin" -n snap -L 4M >"${TEST_DIR}/snap.log" 2>&1
    snap_rc=$?
    attr_before=$(w5_lv_attr snap)
    dd if=/dev/zero of="${TEST_DIR}/origin-mnt/fill.bin" bs=1M count=16 status=none >"${TEST_DIR}/dd.log" 2>&1
    dd_rc=$?
    sync
    sleep 1
    attr_after=$(w5_lv_attr snap)
    dd if="/dev/${W5_VG}/snap" of=/dev/null bs=4k count=1 status=none >"${TEST_DIR}/read.log" 2>&1
    read_rc=$?
    invalid="no"
    printf '%s\n' "${attr_after}" | cut -c5 | grep -qE 'I|S' && invalid="yes"
    attr_type_before=$(printf '%s' "${attr_before}" | cut -c1)
    LOG_INFO "snap_rc=${snap_rc} dd_rc=${dd_rc} attr_before='${attr_before}' attr_after='${attr_after}' read_rc=${read_rc} read_log='$(w5_evidence "${TEST_DIR}/read.log")'"

    assert_eq "snap_rc=${snap_rc} attr_type_before=${attr_type_before:-<none>} invalid_after_overflow=${invalid} read_rc_nonzero=$([ "${read_rc}" -ne 0 ] && echo yes || echo no)" \
        "snap_rc=0 attr_type_before=s invalid_after_overflow=yes read_rc_nonzero=yes" \
        "when the 4M COW area overflows the snapshot must become invalid and reads must fail instead of serving stale data"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if mountpoint -q "${TEST_DIR}/origin-mnt" 2>/dev/null; then
        umount -f "${TEST_DIR}/origin-mnt" >/dev/null 2>&1 || umount -l "${TEST_DIR}/origin-mnt" >/dev/null 2>&1
    fi
    w5_lvm_teardown
    restore_mounts
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
