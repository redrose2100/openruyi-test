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
# @Desc   : fs-layer 12: inotify reports the MOVED_FROM / MOVED_TO pair for a rename
# @TC     : TC-FT-FSLAYER-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_12"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_imgfs_up fs12 64M
    printf 'moving\n' >"${W5_FS_MNT}/old-name.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    w5_inotify_start "${W5_FS_MNT}" 8
    mv "${W5_FS_MNT}/old-name.txt" "${W5_FS_MNT}/new-name.txt"
    w5_inotify_stop 1.5
    events=$(tr '\n' '|' <"${W5_INOTIFY_LOG}" 2>/dev/null)
    from_reported="no"
    grep -q 'MOVED_FROM old-name.txt' "${W5_INOTIFY_LOG}" 2>/dev/null && from_reported="yes"
    to_reported="no"
    grep -qF 'MOVED_TO new-name.txt' "${W5_INOTIFY_LOG}" 2>/dev/null && to_reported="yes"
    LOG_INFO "events='${events}'"

    assert_eq "moved_from=${from_reported} moved_to=${to_reported}" \
        "moved_from=yes moved_to=yes" \
        "a rename inside the watched directory must produce both IN_MOVED_FROM and IN_MOVED_TO"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
