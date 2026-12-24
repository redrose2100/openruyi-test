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
# @Desc   : storage-md 17: lvrename moves both the /dev/<vg>/ name and the /dev/mapper symlink
# @TC     : TC-FT-MD-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_md_17"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_lvm_setup 256M
    w5_lv_create origin 32M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    lvrename "${W5_VG}" origin renamed >"${TEST_DIR}/rename.log" 2>&1
    rename_rc=$?
    new_dev="no"
    [ -b "/dev/${W5_VG}/renamed" ] && new_dev="yes"
    old_dev="yes"
    [ -e "/dev/${W5_VG}/origin" ] || old_dev="no"
    mapper_link="no"
    [ -L "/dev/mapper/${W5_VG}-renamed" ] || [ -b "/dev/mapper/${W5_VG}-renamed" ] && mapper_link="yes"
    lvlist=$(lvs --noheadings -o lv_name "${W5_VG}" 2>/dev/null | tr -d ' ' | tr '\n' ',')
    LOG_INFO "rename_rc=${rename_rc} new_dev=${new_dev} old_dev_present=${old_dev} mapper_link=${mapper_link} lvs='${lvlist}' log='$(w5_evidence "${TEST_DIR}/rename.log")'"

    assert_eq "rename_rc=${rename_rc} new_device=${new_dev} old_device_present=${old_dev} mapper_link=${mapper_link} lvs='${lvlist}'" \
        "rename_rc=0 new_device=yes old_device_present=no mapper_link=yes lvs='renamed,'" \
        "lvrename must publish the new device node and mapper symlink and retire the old name"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_lvm_teardown
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
