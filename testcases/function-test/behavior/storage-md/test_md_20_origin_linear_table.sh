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
# @Desc   : storage-md 20: the origin LV is one linear dm target covering its whole size
# @TC     : TC-FT-MD-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_md_20"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_lvm_setup 256M
    w5_lv_create origin 32M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    table=$(dmsetup table "${W5_VG}-origin" 2>"${TEST_DIR}/table.err")
    table_rc=$?
    target_count=$(printf '%s\n' "${table}" | grep -c .)
    start_sector=$(printf '%s\n' "${table}" | awk 'NR == 1 {print $1}')
    end_sector=$(printf '%s\n' "${table}" | awk 'NR == 1 {print $2}')
    target=$(printf '%s\n' "${table}" | awk 'NR == 1 {print $3}')
    expected_sectors=65536
    span_ok="no"
    [ "${start_sector}" = "0" ] && [ "${end_sector}" = "${expected_sectors}" ] && span_ok="yes"
    LOG_INFO "table_rc=${table_rc} table='${table}' targets=${target_count} span_ok=${span_ok} table_err='$(w5_evidence "${TEST_DIR}/table.err")'"

    assert_eq "table_rc=${table_rc} target='${target:-<none>}' target_count=${target_count} span_0_to_65536=${span_ok}" \
        "table_rc=0 target='linear' target_count=1 span_0_to_65536=yes" \
        "a plain LV must be a single linear mapping from sector 0 to 65536 (32M), not a multi-target device"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_lvm_teardown
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
