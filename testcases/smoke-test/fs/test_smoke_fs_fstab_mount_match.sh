#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: every non-swap fstab mount point is actually mounted
# @TC        :   TC-SMOKE-FS-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_fstab_mount_match"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    test -r /etc/fstab
    fstab_rc=$?
    findmnt -rno TARGET >"${TEST_DIR}/mounted.log" 2>"${TEST_DIR}/findmnt.err"
    findmnt_rc=$?
    # 只取 fstab 第 2 列，跳过注释、空行、swap 与 none。
    awk '$1 !~ /^#/ && NF >= 2 && $3 != "swap" && $2 != "none" {print $2}' /etc/fstab >"${TEST_DIR}/expected.log" 2>/dev/null
    missing=""
    while read -r mp; do
        [ -z "${mp}" ] && continue
        grep -qxF "${mp}" "${TEST_DIR}/mounted.log" || missing="${missing}${mp} "
    done <"${TEST_DIR}/expected.log"

    test "${fstab_rc}" -eq 0 && test "${findmnt_rc}" -eq 0 && test -z "${missing}"
    CHECK_RESULT $? 0 0 "fstab 中每个挂载点都应处于挂载状态, 实际: fstab_rc=${fstab_rc} findmnt_rc=${findmnt_rc} not_mounted='${missing}' expected='$(tr '\n' '|' <"${TEST_DIR}/expected.log")' mounted='$(tr '\n' '|' <"${TEST_DIR}/mounted.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/findmnt.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
