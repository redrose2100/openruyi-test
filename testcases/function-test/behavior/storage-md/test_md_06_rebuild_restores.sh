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
# @Desc   : storage-md 06: re-adding a failed member rebuilds the mirror back to degraded 0
# @TC     : TC-FT-MD-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_06"
PATTERN="w5-rebuild-payload-99"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_loops 2 64M
    w5_md_create raid1 "${W5_LOOPS[@]}"
    if ! w5_md_wait_sync 150; then
        LOG_ERROR "Precondition failed: RAID1 initial sync did not finish: state='$(w5_md_state)'"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    w5_md_write_pattern "${PATTERN}"
    sync
    mdadm --fail "${W5_MD}" "${W5_LOOPS[1]}" >"${TEST_DIR}/fail.log" 2>&1
    mdadm --remove "${W5_MD}" "${W5_LOOPS[1]}" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    mdadm --add "${W5_MD}" "${W5_LOOPS[1]}" >"${TEST_DIR}/add.log" 2>&1
    add_rc=$?
    rebuilt="no"
    w5_md_wait_sync 300 && rebuilt="yes"
    degraded=$(w5_md_field degraded)
    payload=$(w5_md_read_pattern "${#PATTERN}")
    LOG_INFO "remove_rc=${remove_rc} add_rc=${add_rc} rebuild_finished=${rebuilt} degraded='${degraded}' payload='${payload}' add_log='$(w5_evidence "${TEST_DIR}/add.log")'"

    assert_eq "remove_rc=${remove_rc} add_rc=${add_rc} rebuild_finished=${rebuilt} degraded='${degraded}' payload_preserved=$([ "${payload}" = "${PATTERN}" ] && echo yes || echo no)" \
        "remove_rc=0 add_rc=0 rebuild_finished=yes degraded='0' payload_preserved=yes" \
        "after --remove/--add the rebuild must finish, return degraded to 0 and keep the data intact"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_md_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
