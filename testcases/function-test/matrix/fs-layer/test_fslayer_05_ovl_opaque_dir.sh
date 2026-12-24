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
# @Desc   : fs-layer 05: recreating a removed directory makes it opaque, lowerdir entries stay hidden
# @TC     : TC-FT-FSLAYER-05

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_05"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_ovl_up fs05 64M
    mkdir -p "${W5_LOWER}/app"
    printf 'lower-entry\n' >"${W5_LOWER}/app/keep.txt"
    w5_ovl_mount
    if [ "${W5_OVL_RC}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: overlay mount failed rc=${W5_OVL_RC} output='$(w5_evidence "${TEST_DIR}/ovl.log")'"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before=$(ls -A "${W5_MERGE}/app" 2>/dev/null | tr '\n' ',')
    rm -rf "${W5_MERGE}/app"
    mkdir -p "${W5_MERGE}/app"
    printf 'upper-entry\n' >"${W5_MERGE}/app/new.txt"
    after=$(ls -A "${W5_MERGE}/app" 2>/dev/null | tr '\n' ',')
    lower_listing=$(ls -A "${W5_LOWER}/app" 2>/dev/null | tr '\n' ',')
    LOG_INFO "before_merge='${before}' after_merge='${after}' lower='${lower_listing}'"

    assert_eq "before_merge='${before}' after_merge='${after}'" \
        "before_merge='keep.txt,' after_merge='new.txt,'" \
        "a directory recreated after removal must be opaque: the lowerdir entry must not reappear"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
