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
# @Desc   : svc-resource C04: Requires= propagates stop from the dependency to the dependent unit
# @TC     : TC-FT-SVC-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=150
UNIT_A="oeft_svc_13a.service"
UNIT_B="oeft_svc_13b.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT_A}"
    remove_temp_unit "${UNIT_B}"
    cat >"/etc/systemd/system/${UNIT_B}" <<'UNIT'
[Unit]
Description=openruyi requires target fixture
[Service]
Type=simple
ExecStart=/usr/bin/sleep 600
UNIT
    cat >"/etc/systemd/system/${UNIT_A}" <<UNIT
[Unit]
Description=openruyi requires dependent fixture
Requires=${UNIT_B}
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
    a_before=$(systemctl is-active "${UNIT_A}" 2>/dev/null)
    b_before=$(systemctl is-active "${UNIT_B}" 2>/dev/null)
    systemctl stop "${UNIT_B}" >/dev/null 2>&1
    sleep 1
    a_after=$(systemctl is-active "${UNIT_A}" 2>/dev/null)
    LOG_INFO "before A=${a_before} B=${b_before}; after stopping B: A=${a_after}"

    propagated="no"
    [ "${a_before}" = "active" ] && [ "${b_before}" = "active" ] &&
        [ "${a_after}" != "active" ] && propagated="yes"

    assert_eq "requires_stop_propagated=${propagated} A_after=${a_after}" \
        "requires_stop_propagated=yes A_after=inactive" \
        "stopping a Requires= dependency must stop the dependent unit too (C04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT_A}"
    remove_temp_unit "${UNIT_B}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
