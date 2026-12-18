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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: /etc/fstab is readable and every entry has six fields
# @TC        :   TC-SMOKE-FS-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_fstab_readable"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    test -r /etc/fstab
    readable=$?
    entries=$(grep -vcE '^[[:space:]]*(#|$)' /etc/fstab 2>/dev/null)
    malformed=$(awk '!/^[[:space:]]*#/ && NF > 0 && NF != 6 {print}' /etc/fstab 2>/dev/null | wc -l)
    dump_pass_bad=$(awk '!/^[[:space:]]*#/ && NF == 6 && ($5 !~ /^[0-9]+$/ || $6 !~ /^[0-9]+$/) {print}' /etc/fstab 2>/dev/null | wc -l)

    test "${readable}" -eq 0 && test "${entries}" -ge 1 && test "${malformed}" -eq 0 && test "${dump_pass_bad}" -eq 0
    CHECK_RESULT $? 0 0 "/etc/fstab 应可读且每条挂载项为 6 列、dump/pass 为数字, 实际: readable=${readable} entries=${entries} malformed=${malformed} bad_dump_pass=${dump_pass_bad}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
