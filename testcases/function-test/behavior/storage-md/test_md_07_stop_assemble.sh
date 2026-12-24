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
# @Desc   : storage-md 07: --stop then --assemble brings the same data back
# @TC     : TC-FT-MD-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_md.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_w5_md_07"
PATTERN="w5-assemble-payload-77"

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
    mdadm --stop "${W5_MD}" >"${TEST_DIR}/stop.log" 2>&1
    stop_rc=$?
    tries=50
    while [ "${tries}" -gt 0 ] && [ -e "${W5_MD}" ]; do
        sleep 0.1
        tries=$((tries - 1))
    done
    gone="no"
    [ -e "${W5_MD}" ] || gone="yes"
    mdadm --assemble "${W5_MD}" "${W5_LOOPS[@]}" >"${TEST_DIR}/assemble.log" 2>&1
    assemble_rc=$?
    tries=50
    while [ "${tries}" -gt 0 ] && [ ! -b "${W5_MD}" ]; do
        sleep 0.2
        tries=$((tries - 1))
    done
    payload=$(w5_md_read_pattern "${#PATTERN}")
    LOG_INFO "stop_rc=${stop_rc} device_gone=${gone} assemble_rc=${assemble_rc} payload='${payload}' assemble_log='$(w5_evidence "${TEST_DIR}/assemble.log")'"

    assert_eq "stop_rc=${stop_rc} device_gone=${gone} assemble_rc=${assemble_rc} payload_preserved=$([ "${payload}" = "${PATTERN}" ] && echo yes || echo no)" \
        "stop_rc=0 device_gone=yes assemble_rc=0 payload_preserved=yes" \
        "--stop must remove the array device and --assemble must rebuild it from the member superblocks with data intact"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_md_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
