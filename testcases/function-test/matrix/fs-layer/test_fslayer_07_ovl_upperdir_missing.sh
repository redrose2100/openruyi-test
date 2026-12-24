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
# @Desc   : fs-layer 07: a mount with a non-existent upperdir is refused with ENOENT
# @TC     : TC-FT-FSLAYER-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_07"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_ovl_up fs07 64M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    w5_ovl_mount
    control_rc=${W5_OVL_RC}
    w5_ovl_umount
    missing="${W5_FS_MNT}/upper-missing"
    mount -t overlay overlay \
        -o "lowerdir=${W5_LOWER},upperdir=${missing},workdir=${W5_WORK}" "${W5_MERGE}" \
        >"${TEST_DIR}/bad.log" 2>&1
    bad_rc=$?
    enoent="no"
    grep -qiE 'no such file|does not exist' "${TEST_DIR}/bad.log" && enoent="yes"
    refused="no"
    [ "${bad_rc}" -ne 0 ] && refused="yes"
    LOG_INFO "control_rc=${control_rc} missing_upper_rc=${bad_rc} refused=${refused} enoent_reported=${enoent} bad_log='$(w5_evidence "${TEST_DIR}/bad.log")'"

    assert_eq "control_rc=${control_rc} upper_missing_refused=${refused} enoent_reported=${enoent}" \
        "control_rc=0 upper_missing_refused=yes enoent_reported=yes" \
        "a valid overlay mount must succeed while an absent upperdir must be refused with ENOENT (32)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
