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
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   systemd service start/stop/enable/disable lifecycle
# @TC        :   TC-TR-0003-01
# @Upstream  :   testcases/functional/system/TC-TR-0003-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

SERVICE_NAME="ruyi-test.service"
UNIT_FILE="/etc/systemd/system/${SERVICE_NAME}"
TEST_DIR="/tmp/oe_test_system_service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    if ! command -v systemctl >/dev/null 2>&1; then
        # systemd is part of the base image this suite tests; its absence is red.
        LOG_ERROR "systemctl is not available, systemd is required by this case"
        exit 1
    fi
    rm -f "${UNIT_FILE}"
    cat >"${UNIT_FILE}" <<'EOF'
[Unit]
Description=openRuyi mugen lifecycle test service

[Service]
Type=simple
ExecStart=/usr/bin/sleep infinity

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    if [ $? -ne 0 ]; then
        LOG_ERROR "systemctl daemon-reload failed while installing ${UNIT_FILE}"
        exit 1
    fi
    # The unit must be known to systemd before the lifecycle steps judge it; a unit
    # file that systemd cannot read would otherwise look like "start failed".
    systemctl cat "${SERVICE_NAME}" >/dev/null 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "systemd does not know ${SERVICE_NAME} after writing ${UNIT_FILE}: $(systemctl cat "${SERVICE_NAME}" 2>&1 | tail -n 3)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: after start the service is active.
    systemctl start "${SERVICE_NAME}"
    start_rc=$?
    active_state=$(systemctl is-active "${SERVICE_NAME}")
    test "${start_rc}" -eq 0 && test "${active_state}" = "active"
    CHECK_RESULT $? 0 0 "service is not active after start: rc=${start_rc} state=${active_state}"

    # Expected result 2: after stop the service is inactive.
    systemctl stop "${SERVICE_NAME}"
    stop_rc=$?
    inactive_state=$(systemctl is-active "${SERVICE_NAME}")
    test "${stop_rc}" -eq 0 && test "${inactive_state}" = "inactive"
    CHECK_RESULT $? 0 0 "service is not inactive after stop: rc=${stop_rc} state=${inactive_state}"

    # Expected result 3: after enable the unit is enabled.
    systemctl enable "${SERVICE_NAME}" >/dev/null 2>&1
    enable_rc=$?
    enabled_state=$(systemctl is-enabled "${SERVICE_NAME}" 2>/dev/null)
    test "${enable_rc}" -eq 0 && test "${enabled_state}" = "enabled"
    CHECK_RESULT $? 0 0 "service is not enabled: rc=${enable_rc} state=${enabled_state}"

    # Expected result 4: after disable the unit is disabled.
    systemctl disable "${SERVICE_NAME}" >/dev/null 2>&1
    disable_rc=$?
    disabled_state=$(systemctl is-enabled "${SERVICE_NAME}" 2>/dev/null)
    test "${disable_rc}" -eq 0 && test "${disabled_state}" = "disabled"
    CHECK_RESULT $? 0 0 "service is not disabled: rc=${disable_rc} state=${disabled_state}"

    # Expected result 5a: the unit file exists now and is removed.
    test -s "${UNIT_FILE}" && rm -f "${UNIT_FILE}" && test ! -e "${UNIT_FILE}"
    CHECK_RESULT $? 0 0 "unit file ${UNIT_FILE} was not removed."

    # Expected result 5b: daemon-reload succeeds without error.
    reload_log="${TEST_DIR}/system_service_reload.log"
    mkdir -p "$(dirname "${reload_log}")"
    systemctl daemon-reload >"${reload_log}" 2>&1
    reload_rc=$?
    test "${reload_rc}" -eq 0 && test ! -s "${reload_log}"
    CHECK_RESULT $? 0 0 "systemctl daemon-reload failed after unit removal, rc=${reload_rc}: $(cat "${reload_log}")"

    # Expected result 5c: the unit can no longer be found.
    query_log="${TEST_DIR}/system_service_query.log"
    systemctl is-enabled "${SERVICE_NAME}" >"${query_log}" 2>&1
    query_rc=$?
    systemctl cat "${SERVICE_NAME}" >>"${query_log}" 2>&1
    query_cat_rc=$?
    LOG_INFO "removed unit diagnostic: $(head -n 1 "${query_log}")"
    # Both the state query and the unit lookup must now fail; the wording is not
    # asserted because systemctl's message differs between versions.
    test "${query_rc}" -ne 0 && test "${query_cat_rc}" -ne 0
    CHECK_RESULT $? 0 0 "removed unit is still reported by systemctl, rc=${query_rc}/${query_cat_rc}: $(cat "${query_log}")"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    systemctl disable "${SERVICE_NAME}" >/dev/null 2>&1
    rm -f "${UNIT_FILE}"
    systemctl daemon-reload >/dev/null 2>&1
    restore_rc=0
    if systemctl cat "${SERVICE_NAME}" >/dev/null 2>&1; then
        LOG_ERROR "${SERVICE_NAME} is still known to systemd after cleanup"
        restore_rc=1
    fi
    if systemctl is-active "${SERVICE_NAME}" >/dev/null 2>&1; then
        LOG_ERROR "${SERVICE_NAME} is still active after cleanup"
        restore_rc=1
    fi
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
    if [ "${restore_rc}" -ne 0 ]; then
        exit "${restore_rc}"
    fi
}


main "$@"
