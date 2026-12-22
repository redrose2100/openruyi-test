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
# @Desc   : svc-resource C02: reload does not count as a restart (NRestarts stays 0)
# @TC     : TC-FT-SVC-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_18.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi reload-not-restart fixture
[Service]
Type=simple
ExecStart=/usr/bin/sleep 600
ExecReload=/bin/true
Restart=on-failure
UNIT
    systemctl daemon-reload
    systemctl start "${UNIT}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    pid_before=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)
    systemctl reload "${UNIT}" >"/tmp/oeft_svc_18.reload" 2>&1
    reload_rc=$?
    sleep 1
    pid_after=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)
    restarts=$(systemctl show -p NRestarts --value "${UNIT}" 2>/dev/null)
    active_state=$(systemctl show -p ActiveState --value "${UNIT}" 2>/dev/null)
    pid_same="no"
    [ -n "${pid_before}" ] && [ "${pid_before}" = "${pid_after}" ] && pid_same="yes"
    no_restart="no"
    [ "${restarts}" = "0" ] && no_restart="yes"
    LOG_INFO "reload=${reload_rc} pid ${pid_before} -> ${pid_after} NRestarts=${restarts} ActiveState=${active_state}"

    assert_eq "reload=${reload_rc} pid_same=${pid_same} restarts=NRestarts_zero active=${active_state}" \
        "reload=0 pid_same=yes restarts=NRestarts_zero active=active" \
        "reload must keep the service active with the same PID and NRestarts=0 (C02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_18.reload
    LOG_INFO "End to restore the test environment."
}

main "$@"
