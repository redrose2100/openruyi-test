#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: a system bus implementation is active and reachable
# @TC        :   TC-SMOKE-SERVICE-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_service_dbus_active"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bus_unit=""
    for unit in dbus.service dbus-broker.service; do
        if systemctl is-active --quiet "${unit}"; then
            bus_unit="${unit}"
            break
        fi
    done
    systemctl is-active dbus.service dbus-broker.service >"${TEST_DIR}/states.log" 2>&1

    test -n "${bus_unit}" && test -S /run/dbus/system_bus_socket
    CHECK_RESULT $? 0 0 "系统总线服务应 active 且 /run/dbus/system_bus_socket 存在, 实际: unit='${bus_unit:-none}' states='$(tr '\n' '|' <"${TEST_DIR}/states.log")' socket=$(test -S /run/dbus/system_bus_socket && echo present || echo missing)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
