#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : storage: online LV extend plus resize2fs makes the mounted fs grow
# @TC     : TC-FT-STO-21

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_storage_21_lvm_extend"
VG="oeft_vg_ext"
LV="oeft_lv_ext"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    DNF_INSTALL lvm2 >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install lvm2"; exit 1; }
    require_cmd pvcreate vgcreate lvcreate lvextend mkfs.ext4 resize2fs mount losetup truncate
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/mnt"
    tmp_disk 128M ext || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
    if ! loop_dev "${TMP_DISK_PATH}"; then
        fixture_skip no_loop_device "losetup -f on ${TMP_DISK_PATH} returned no block device"
    fi
    pvcreate -ff -y "${LOOP_DEV}" >/dev/null 2>&1
    vgcreate "${VG}" "${LOOP_DEV}" >/dev/null 2>&1
    lvcreate -y -L 32M -n "${LV}" "${VG}" >/dev/null 2>&1
    mkfs.ext4 -q -F "/dev/${VG}/${LV}" >/dev/null 2>&1
    mount "/dev/${VG}/${LV}" "${TEST_DIR}/mnt" || {
        LOG_ERROR "Precondition failed: mount /dev/${VG}/${LV} failed"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    df -k "${TEST_DIR}/mnt" >"${TEST_DIR}/df.before"
    before=$(awk 'NR == 2 {print $2}' "${TEST_DIR}/df.before")
    lvextend -L+32M "/dev/${VG}/${LV}" >"${TEST_DIR}/extend.log" 2>&1
    extend_rc=$?
    resize2fs "/dev/${VG}/${LV}" >"${TEST_DIR}/resize.log" 2>&1
    resize_rc=$?
    df -k "${TEST_DIR}/mnt" >"${TEST_DIR}/df.after"
    after=$(awk 'NR == 2 {print $2}' "${TEST_DIR}/df.after")
    LOG_INFO "1K blocks before=${before:-<none>} after=${after:-<none>} extend_rc=${extend_rc} resize_rc=${resize_rc}"

    if [ "${extend_rc}" -eq 0 ] && [ "${resize_rc}" -eq 0 ] &&
        [ -n "${before}" ] && [ -n "${after}" ] && [ "${after}" -gt "${before}" ]; then
        actual="grown=yes"
    else
        actual="grow=failed before=${before:-<none>} after=${after:-<none>}"
    fi
    assert_eq "${actual}" "grown=yes" \
        "lvextend + resize2fs must increase the mounted ext4 size (before ${before:-?} -> after ${after:-?})"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    umount "${TEST_DIR}/mnt" >/dev/null 2>&1
    lvremove -f "/dev/${VG}/${LV}" >/dev/null 2>&1
    vgremove -f "${VG}" >/dev/null 2>&1
    [ -n "${LOOP_DEV}" ] && pvremove -ff -y "${LOOP_DEV}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
