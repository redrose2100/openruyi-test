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
# @Desc   : svc-resource C04: Wants= dependency failure does not propagate to the dependent
# @TC     : TC-FT-SVC-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=150
UNIT_A="oeft_svc_15a.service"
UNIT_B="oeft_svc_15b.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT_A}"
    remove_temp_unit "${UNIT_B}"
    cat >"/etc/systemd/system/${UNIT_B}" <<'UNIT'
[Unit]
Description=openruyi failing wanted fixture
[Service]
Type=simple
ExecStart=/bin/false
Restart=no
UNIT
    cat >"/etc/systemd/system/${UNIT_A}" <<UNIT
[Unit]
Description=openruyi wants failing fixture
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

    # 先显式把 B 置为失败，再启动 A：Wants 失败不得阻止 A 起来。
    systemctl start "${UNIT_B}" >/dev/null 2>&1
    b_state=$(systemctl show -p ActiveState --value "${UNIT_B}" 2>/dev/null)
    systemctl start "${UNIT_A}" >"/tmp/oeft_svc_15.start" 2>&1
    start_rc=$?
    a_state=$(systemctl show -p ActiveState --value "${UNIT_A}" 2>/dev/null)
    LOG_INFO "B=${b_state} A start rc=${start_rc} A=${a_state}"
    survived="no"
    [ "${b_state}" = "failed" ] && [ "${a_state}" = "active" ] && survived="yes"

    assert_eq "wants_failure_isolated=${survived} A=${a_state} B=${b_state}" \
        "wants_failure_isolated=yes A=active B=failed" \
        "a failing Wants= dependency must not stop the dependent unit (C04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT_A}"
    remove_temp_unit "${UNIT_B}"
    rm -f /tmp/oeft_svc_15.start
    LOG_INFO "End to restore the test environment."
}

main "$@"
