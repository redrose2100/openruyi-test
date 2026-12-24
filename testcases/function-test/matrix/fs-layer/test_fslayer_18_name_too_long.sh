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
# @Desc   : fs-layer 18: a 256-byte name is refused with ENAMETOOLONG while 255 bytes works
# @TC     : TC-FT-FSLAYER-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_18"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_imgfs_up fs18 64M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    long_name=$(printf 'a%.0s' $(seq 1 256))
    short_name=$(printf 'a%.0s' $(seq 1 255))
    touch "${W5_FS_MNT}/${long_name}" >"${TEST_DIR}/long.log" 2>&1
    long_rc=$?
    touch "${W5_FS_MNT}/${short_name}" >"${TEST_DIR}/short.log" 2>&1
    short_rc=$?
    enametoolong="no"
    grep -qi 'File name too long' "${TEST_DIR}/long.log" && enametoolong="yes"
    long_exists="no"
    [ -e "${W5_FS_MNT}/${long_name}" ] && long_exists="yes"
    short_exists="no"
    [ -e "${W5_FS_MNT}/${short_name}" ] && short_exists="yes"
    LOG_INFO "long_rc=${long_rc} enametoolong=${enametoolong} long_exists=${long_exists} short_rc=${short_rc} short_exists=${short_exists} long_log='$(w5_evidence "${TEST_DIR}/long.log")'"

    assert_eq "long_rc=${long_rc} enametoolong=${enametoolong} long_created=${long_exists} short_rc=${short_rc} short_created=${short_exists}" \
        "long_rc=1 enametoolong=yes long_created=no short_rc=0 short_created=yes" \
        "ext4 must reject a 256-byte name with ENAMETOOLONG and accept the 255-byte boundary case"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
