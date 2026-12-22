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
# @Desc   : svc-resource C01: a stopped unit reports inactive everywhere
# @TC     : TC-FT-SVC-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_02.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi inactive state fixture
[Service]
Type=simple
ExecStart=/usr/bin/sleep 600
UNIT
    systemctl daemon-reload
    systemctl start "${UNIT}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl stop "${UNIT}" >"/tmp/oeft_svc_02.stop" 2>&1
    stop_rc=$?
    is_active=$(systemctl is-active "${UNIT}" 2>/dev/null)
    active_state=$(systemctl show -p ActiveState --value "${UNIT}" 2>/dev/null)
    sub_state=$(systemctl show -p SubState --value "${UNIT}" 2>/dev/null)
    main_pid=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)

    assert_eq "stop=${stop_rc} is_active=${is_active} ActiveState=${active_state} SubState=${sub_state} MainPID=${main_pid}" \
        "stop=0 is_active=inactive ActiveState=inactive SubState=dead MainPID=0" \
        "after stop the unit must be inactive/dead with no MainPID (C01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_02.stop
    LOG_INFO "End to restore the test environment."
}

main "$@"
