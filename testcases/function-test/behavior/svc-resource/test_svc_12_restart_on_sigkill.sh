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
# @Desc   : svc-resource C03: SIGKILL on the main process triggers a restart with a new PID
# @TC     : TC-FT-SVC-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
UNIT="oeft_svc_12.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi restart after SIGKILL fixture
[Service]
Type=simple
ExecStart=/usr/bin/sleep 600
Restart=on-failure
RestartSec=1
StartLimitBurst=100
StartLimitIntervalSec=60
UNIT
    systemctl daemon-reload
    systemctl start "${UNIT}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    pid_before=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)
    case "${pid_before}" in
    '' | 0 | *[!0-9]*)
        LOG_ERROR "Precondition failed: unit has no MainPID (pid='${pid_before}')"
        assert_eq "pid=missing" "pid=present" "the unit must have a MainPID before SIGKILL"
        LOG_INFO "End to run test."
        return 0
        ;;
    esac
    kill -KILL "${pid_before}" 2>/dev/null
    pid_after=${pid_before}
    for _try in $(seq 1 30); do
        pid_after=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)
        if [ -n "${pid_after}" ] && [ "${pid_after}" != "0" ] && [ "${pid_after}" != "${pid_before}" ]; then
            break
        fi
        sleep 0.5
    done
    restarts=$(systemctl show -p NRestarts --value "${UNIT}" 2>/dev/null)
    replaced="no"
    [ "${pid_after}" != "${pid_before}" ] && [ "${pid_after}" != "0" ] && replaced="yes"
    LOG_INFO "pid_before=${pid_before} pid_after=${pid_after} NRestarts=${restarts}"

    assert_eq "restarted=${replaced} NRestarts_nonzero=$([ "${restarts:-0}" -ge 1 ] && echo yes || echo no)" \
        "restarted=yes NRestarts_nonzero=yes" \
        "SIGKILL of the main process must be followed by a restart with a new MainPID (C03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
