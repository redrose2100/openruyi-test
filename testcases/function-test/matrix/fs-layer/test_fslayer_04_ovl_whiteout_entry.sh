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
# @Desc   : fs-layer 04: the whiteout for a merged unlink is a 0:0 character device in upperdir
# @TC     : TC-FT-FSLAYER-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_04"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_ovl_up fs04 64M
    printf 'whiteout\n' >"${W5_LOWER}/vanished.txt"
    w5_ovl_mount
    if [ "${W5_OVL_RC}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: overlay mount failed rc=${W5_OVL_RC} output='$(w5_evidence "${TEST_DIR}/ovl.log")'"
        exit 1
    fi
    rm -f "${W5_MERGE}/vanished.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    upper_path="${W5_UPPER}/vanished.txt"
    entry_type=$(stat -c %F "${upper_path}" 2>"${TEST_DIR}/stat.err")
    stat_rc=$?
    device=$(stat -c '%t:%T' "${upper_path}" 2>/dev/null)
    LOG_INFO "path=${upper_path} stat_rc=${stat_rc} type='${entry_type}' dev='${device}' stat_err='$(w5_evidence "${TEST_DIR}/stat.err")'"

    assert_eq "upper_entry_type='${entry_type:-<none>}' device='${device:-<none>}'" \
        "upper_entry_type='character special file' device='0:0'" \
        "overlay must materialise the whiteout as a 0:0 character device in upperdir (not a plain delete)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
