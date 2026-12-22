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
# @Desc   : svc-resource C04: a failed Requires= dependency prevents the dependent from running
# @TC     : TC-FT-SVC-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=150
UNIT_A="oeft_svc_14a.service"
UNIT_B="oeft_svc_14b.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT_A}"
    remove_temp_unit "${UNIT_B}"
    cat >"/etc/systemd/system/${UNIT_B}" <<'UNIT'
[Unit]
Description=openruyi failing required fixture
[Service]
Type=simple
ExecStart=/bin/false
Restart=no
UNIT
    cat >"/etc/systemd/system/${UNIT_A}" <<UNIT
[Unit]
Description=openruyi dependent on failing fixture
Requires=${UNIT_B}
After=${UNIT_B}
[Service]
Type=simple
ExecStart=/usr/bin/sleep 600
Restart=no
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT_A}" >"/tmp/oeft_svc_14.start" 2>&1
    start_rc=$?
    a_state=$(systemctl show -p ActiveState --value "${UNIT_A}" 2>/dev/null)
    b_state=$(systemctl show -p ActiveState --value "${UNIT_B}" 2>/dev/null)
    detail=$(tr '\n' ' ' <"/tmp/oeft_svc_14.start")
    LOG_INFO "start rc=${start_rc} A=${a_state} B=${b_state} output='${detail}'"
    blocked="no"
    [ "${a_state}" != "active" ] && blocked="yes"

    assert_eq "dependent_running=$([ "${a_state}" = "active" ] && echo yes || echo no) dependency=${b_state}" \
        "dependent_running=no dependency=failed" \
        "a Requires= dependency that fails must keep the dependent unit from running (C04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT_A}"
    remove_temp_unit "${UNIT_B}"
    rm -f /tmp/oeft_svc_14.start
    LOG_INFO "End to restore the test environment."
}

main "$@"
