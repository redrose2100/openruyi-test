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
# @Desc   : fs-layer 10: inotify reports IN_MODIFY when an existing file is written
# @TC     : TC-FT-FSLAYER-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_10"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_imgfs_up fs10 64M
    printf 'before\n' >"${W5_FS_MNT}/modified.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    w5_inotify_start "${W5_FS_MNT}" 8
    printf 'after\n' >>"${W5_FS_MNT}/modified.txt"
    sync
    w5_inotify_stop 1.5
    events=$(tr '\n' '|' <"${W5_INOTIFY_LOG}" 2>/dev/null)
    reported="no"
    grep -qF 'MODIFY modified.txt' "${W5_INOTIFY_LOG}" 2>/dev/null && reported="yes"
    content=$(cat "${W5_FS_MNT}/modified.txt" 2>/dev/null | tr '\n' ',')
    LOG_INFO "events='${events}' content='${content}'"

    assert_eq "modify_event_reported=${reported}" \
        "modify_event_reported=yes" \
        "appending to a watched file must deliver IN_MODIFY for that name"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
