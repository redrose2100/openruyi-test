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
# @Desc   : svc-resource C06: a failed unit leaves no leftover child processes
# @TC     : TC-FT-SVC-23

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=150
UNIT="oeft_svc_23.service"
CHILD_FILE="/run/oeft_svc_23.child"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    rm -f "${CHILD_FILE}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi failed unit child fixture
[Service]
Type=simple
ExecStart=/bin/sh -c 'sleep 600 & echo $! > /run/oeft_svc_23.child; exit 1'
KillMode=control-group
Restart=no
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >/dev/null 2>&1
    child=""
    for _try in $(seq 1 20); do
        [ -s "${CHILD_FILE}" ] && child=$(tr -d ' \n' <"${CHILD_FILE}")
        [ -n "${child}" ] && break
        sleep 0.2
    done
    if [ -z "${child}" ]; then
        LOG_ERROR "Precondition failed: failed unit did not record a child pid"
        assert_eq "child_pid=missing" "child_pid=recorded" "the fixture service must spawn a child"
        LOG_INFO "End to run test."
        return 0
    fi
    active_state="active"
    for _try in $(seq 1 20); do
        active_state=$(systemctl is-active "${UNIT}" 2>/dev/null)
        [ "${active_state}" = "failed" ] && break
        sleep 0.3
    done
    sleep 1
    child_state="alive"
    [ -d "/proc/${child}" ] || child_state="gone"
    restarts=$(systemctl show -p NRestarts --value "${UNIT}" 2>/dev/null)
    LOG_INFO "unit=${active_state} child=${child} state=${child_state} NRestarts=${restarts}"

    assert_eq "unit=${active_state} child=${child_state}" \
        "unit=failed child=gone" \
        "a failed unit must not leave the sleep child running after the failure (C06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f "${CHILD_FILE}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
