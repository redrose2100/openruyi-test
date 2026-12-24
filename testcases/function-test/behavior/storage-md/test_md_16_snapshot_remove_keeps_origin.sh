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
# @Desc   : storage-md 16: lvremove of a snapshot leaves the origin device and its data untouched
# @TC     : TC-FT-MD-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_16"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools mkfs.ext4 mount umount
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/origin-mnt"
    if ! snapshot_mounts; then
        LOG_ERROR "Precondition failed: cannot snapshot the mount table"
        exit 1
    fi
    w5_lvm_setup 256M
    w5_lv_create origin 32M
    mkfs.ext4 -q "/dev/${W5_VG}/origin" >"${TEST_DIR}/mkfs.log" 2>&1 || {
        LOG_ERROR "Precondition failed: mkfs.ext4 failed: $(w5_evidence "${TEST_DIR}/mkfs.log")"
        exit 1
    }
    mount "/dev/${W5_VG}/origin" "${TEST_DIR}/origin-mnt" || {
        LOG_ERROR "Precondition failed: mount origin failed"
        exit 1
    }
    printf 'origin-payload\n' >"${TEST_DIR}/origin-mnt/data.txt"
    sync
    lvcreate -y -s "/dev/${W5_VG}/origin" -n snap -L 8M >"${TEST_DIR}/snap.log" 2>&1 || {
        LOG_ERROR "Precondition failed: lvcreate -s failed: $(w5_evidence "${TEST_DIR}/snap.log")"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    lvremove -f "${W5_VG}/snap" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    snap_present="no"
    [ -e "/dev/${W5_VG}/snap" ] && snap_present="yes"
    lvlist=$(lvs --noheadings -o lv_name "${W5_VG}" 2>/dev/null | tr -d ' ' | tr '\n' ',')
    content=$(cat "${TEST_DIR}/origin-mnt/data.txt" 2>/dev/null)
    origin_present="no"
    [ -b "/dev/${W5_VG}/origin" ] && origin_present="yes"
    LOG_INFO "remove_rc=${remove_rc} snap_present=${snap_present} lvs='${lvlist}' origin_present=${origin_present} content='${content}' remove_log='$(w5_evidence "${TEST_DIR}/remove.log")'"

    assert_eq "remove_rc=${remove_rc} snap_device_present=${snap_present} lvs='${lvlist}' origin_device=${origin_present} content='${content}'" \
        "remove_rc=0 snap_device_present=no lvs='origin,' origin_device=yes content='origin-payload'" \
        "removing the snapshot must drop only that LV while the mounted origin keeps its bytes"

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
