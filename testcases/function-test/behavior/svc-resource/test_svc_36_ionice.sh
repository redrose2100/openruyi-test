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
# @Desc   : svc-resource D04: IOSchedulingClass=idle is visible through ionice for the service
# @TC     : TC-FT-SVC-36

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_36.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl ionice
    remove_temp_unit "${UNIT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi ionice fixture
[Service]
Type=simple
IOSchedulingClass=idle
ExecStart=/usr/bin/sleep 600
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >/dev/null 2>&1
    pid=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)
    io_class=""
    if [ -n "${pid}" ] && [ "${pid}" != "0" ]; then
        io_class=$(ionice -p "${pid}" 2>/dev/null | head -n 1)
    fi
    unit_class=$(systemctl show -p IOSchedulingClass --value "${UNIT}" 2>/dev/null)
    LOG_INFO "pid=${pid} ionice='${io_class}' unit class=${unit_class}"
    idle="no"
    case "${io_class}" in
    *idle*) idle="yes" ;;
    esac

    assert_eq "ionice_idle=${idle} unit_class=${unit_class}" \
        "ionice_idle=yes unit_class=idle" \
        "IOSchedulingClass=idle must show up as ionice class idle for MainPID (D04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
