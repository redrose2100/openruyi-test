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
# @Desc   : svc-resource C03: a successful exit is not restarted by Restart=on-failure
# @TC     : TC-FT-SVC-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_10.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi no-restart-on-success fixture
[Service]
Type=simple
ExecStart=/bin/true
Restart=on-failure
RestartSec=1
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >/dev/null 2>&1
    sleep 3
    restarts=$(systemctl show -p NRestarts --value "${UNIT}" 2>/dev/null)
    active_state=$(systemctl show -p ActiveState --value "${UNIT}" 2>/dev/null)
    sub_state=$(systemctl show -p SubState --value "${UNIT}" 2>/dev/null)
    restarted="no"
    [ "${restarts:-0}" -ge 1 ] && restarted="yes"

    assert_eq "restarted=${restarted} ActiveState=${active_state} SubState=${sub_state}" \
        "restarted=no ActiveState=inactive SubState=dead" \
        "an ExecStart exit 0 must not be restarted by Restart=on-failure (C03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
