#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : svc-resource C05: the cronie package-declared crond unit starts from a stopped state
# @TC     : TC-FT-SVC-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_svc_20_crond"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if ! dnf -y install cronie >"${TEST_DIR}/install.log" 2>&1; then
        LOG_ERROR "Precondition failed: dnf install cronie failed: $(tail -n 5 "${TEST_DIR}/install.log" | tr '\n' ' ')"
        exit 1
    fi
    snapshot_service crond
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start crond >"${TEST_DIR}/start.log" 2>&1
    start_rc=$?
    active_state=$(systemctl show -p ActiveState --value crond 2>/dev/null)
    sub_state=$(systemctl show -p SubState --value crond 2>/dev/null)
    main_pid=$(systemctl show -p MainPID --value crond 2>/dev/null)
    pid_alive="no"
    if [ -n "${main_pid}" ] && [ "${main_pid}" != "0" ] && [ -d "/proc/${main_pid}" ]; then
        pid_alive="yes"
    fi

    assert_eq "start=${start_rc} ActiveState=${active_state} SubState=${sub_state} main_pid_alive=${pid_alive}" \
        "start=0 ActiveState=active SubState=running main_pid_alive=yes" \
        "the cronie crond unit must start and keep a live MainPID (C05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_service
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
