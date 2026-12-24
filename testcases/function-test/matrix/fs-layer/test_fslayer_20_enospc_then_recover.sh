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
# @Desc   : fs-layer 20: a full filesystem returns ENOSPC, keeps existing data and recovers after free
# @TC     : TC-FT-FSLAYER-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_20"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_tmpfs_up fs20 4M
    printf 'precious\n' >"${W5_FS_MNT}/keep.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before=$(md5sum "${W5_FS_MNT}/keep.txt" 2>/dev/null | awk '{print $1}')
    dd if=/dev/zero of="${W5_FS_MNT}/fill.bin" bs=1M count=8 >"${TEST_DIR}/dd.log" 2>&1
    full_rc=$?
    enospc="no"
    grep -q 'No space left on device' "${TEST_DIR}/dd.log" && enospc="yes"
    after=$(md5sum "${W5_FS_MNT}/keep.txt" 2>/dev/null | awk '{print $1}')
    intact="no"
    [ -n "${before}" ] && [ "${before}" = "${after}" ] && intact="yes"
    usage_full=$(df -h --output=pcent "${W5_FS_MNT}" 2>/dev/null | tail -n 1 | tr -d ' ')
    rm -f "${W5_FS_MNT}/fill.bin"
    printf 'after-free\n' >"${W5_FS_MNT}/again.txt" 2>"${TEST_DIR}/again.err"
    again_rc=$?
    usage_after=$(df -h --output=pcent "${W5_FS_MNT}" 2>/dev/null | tail -n 1 | tr -d ' ')
    LOG_INFO "full_rc=${full_rc} enospc=${enospc} data_intact=${intact} usage_full=${usage_full} again_rc=${again_rc} usage_after=${usage_after} again_err='$(w5_evidence "${TEST_DIR}/again.err")'"

    assert_eq "full_rc=${full_rc} enospc=${enospc} data_intact=${intact} usage_full=${usage_full} again_rc=${again_rc}" \
        "full_rc=1 enospc=yes data_intact=yes usage_full=100% again_rc=0" \
        "a full filesystem must report ENOSPC, keep existing files intact and accept writes again after space is freed"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
