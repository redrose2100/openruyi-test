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
# @Desc      :   Smoke test: no mounted filesystem is completely out of space
# @TC        :   TC-SMOKE-LOG-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_no_disk_full"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    df -P >"${TEST_DIR}/df.log" 2>"${TEST_DIR}/df.err"
    df_rc=$?
    mount_count=$(awk 'NR > 1 && $5 ~ /^[0-9]+%$/ {count++} END {print count + 0}' "${TEST_DIR}/df.log")
    full=$(awk 'NR > 1 && $5 ~ /^[0-9]+%$/ {usage = $5; sub("%", "", usage); if (usage >= 100) print}' "${TEST_DIR}/df.log" | wc -l)
    no_avail=$(awk 'NR > 1 && $5 ~ /^[0-9]+%$/ && $4 == 0 {print}' "${TEST_DIR}/df.log" | wc -l)

    test "${df_rc}" -eq 0 && test "${mount_count}" -ge 1 && test "${full}" -eq 0 && test "${no_avail}" -eq 0
    CHECK_RESULT $? 0 0 "不应有挂载点使用率达 100% 或可用块为 0, 实际: rc=${df_rc} mounts=${mount_count} full=${full} zero_available=${no_avail} full_list='$(awk 'NR > 1 && $5 ~ /^[0-9]+%$/ {usage = $5; sub("%", "", usage); if (usage >= 100) print $6 "=" $5}' "${TEST_DIR}/df.log" | tr '\n' '|')' stderr='$(cat "${TEST_DIR}/df.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
