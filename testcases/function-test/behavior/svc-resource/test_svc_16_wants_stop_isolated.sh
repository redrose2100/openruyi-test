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
# @Desc   : svc-resource C04: stopping a Wants= dependency leaves the dependent running
# @TC     : TC-FT-SVC-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=150
UNIT_A="oeft_svc_16a.service"
UNIT_B="oeft_svc_16b.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT_A}"
    remove_temp_unit "${UNIT_B}"
    cat >"/etc/systemd/system/${UNIT_B}" <<'UNIT'
[Unit]
Description=openruyi wanted stop fixture
[Service]
Type=simple
ExecStart=/usr/bin/sleep 600
UNIT
    cat >"/etc/systemd/system/${UNIT_A}" <<UNIT
[Unit]
Description=openruyi wants stop dependent fixture
Wants=${UNIT_B}
After=${UNIT_B}
[Service]
Type=simple
ExecStart=/usr/bin/sleep 600
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT_A}" >/dev/null 2>&1
    b_before=$(systemctl is-active "${UNIT_B}" 2>/dev/null)
    systemctl stop "${UNIT_B}" >/dev/null 2>&1
    sleep 1
    a_after=$(systemctl is-active "${UNIT_A}" 2>/dev/null)
    b_after=$(systemctl is-active "${UNIT_B}" 2>/dev/null)
    LOG_INFO "B before=${b_before} after=${b_after}; A after=${a_after}"
    isolated="no"
    [ "${b_before}" = "active" ] && [ "${a_after}" = "active" ] && isolated="yes"

    assert_eq "wants_stop_isolated=${isolated} A=${a_after} B=${b_after}" \
        "wants_stop_isolated=yes A=active B=inactive" \
        "stopping a Wants= dependency must leave the dependent unit active (C04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT_A}"
    remove_temp_unit "${UNIT_B}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
