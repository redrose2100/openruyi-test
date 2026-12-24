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
# @Desc   : fs-layer 13: watching the file itself delivers IN_DELETE_SELF when it is unlinked
# @TC     : TC-FT-FSLAYER-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_13"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_imgfs_up fs13 64M
    printf 'self\n' >"${W5_FS_MNT}/self.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    w5_inotify_start "${W5_FS_MNT}/self.txt" 8
    rm -f "${W5_FS_MNT}/self.txt"
    w5_inotify_stop 1.5
    events=$(tr '\n' '|' <"${W5_INOTIFY_LOG}" 2>/dev/null)
    reported="no"
    grep -q 'DELETE_SELF' "${W5_INOTIFY_LOG}" 2>/dev/null && reported="yes"
    LOG_INFO "events='${events}'"

    assert_eq "delete_self_reported=${reported}" \
        "delete_self_reported=yes" \
        "unlinking a file that carries its own watch must deliver IN_DELETE_SELF"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
