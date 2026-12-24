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
# @Desc   : fs-layer 08: workdir must differ from upperdir, the same directory is refused with EINVAL
# @TC     : TC-FT-FSLAYER-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_08"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_ovl_up fs08 64M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    w5_ovl_mount
    control_rc=${W5_OVL_RC}
    w5_ovl_umount
    mount -t overlay overlay \
        -o "lowerdir=${W5_LOWER},upperdir=${W5_UPPER},workdir=${W5_UPPER}" "${W5_MERGE}" \
        >"${TEST_DIR}/same.log" 2>&1
    same_rc=$?
    refused="no"
    [ "${same_rc}" -ne 0 ] && refused="yes"
    LOG_INFO "control_rc=${control_rc} same_dir_rc=${same_rc} refused=${refused} same_log='$(w5_evidence "${TEST_DIR}/same.log")'"

    assert_eq "control_rc=${control_rc} same_workdir_rc=${same_rc} refused=${refused}" \
        "control_rc=0 same_workdir_rc=nonzero refused=yes" \
        "overlay must refuse workdir == upperdir instead of mounting a self-referencing upper layer"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
