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
# @Desc   : svc-resource C02: reload without ExecReload is refused, not silently accepted
# @TC     : TC-FT-SVC-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_08.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi no-ExecReload fixture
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

    systemctl reload "${UNIT}" >"/tmp/oeft_svc_08.reload" 2>&1
    reload_rc=$?
    pid=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)
    detail=$(tr '\n' ' ' <"/tmp/oeft_svc_08.reload")
    refused="no"
    [ "${reload_rc}" -ne 0 ] && refused="yes"
    pid_alive="no"
    [ -n "${pid}" ] && [ "${pid}" != "0" ] && [ -d "/proc/${pid}" ] && pid_alive="yes"
    LOG_INFO "reload rc=${reload_rc} pid=${pid} output='${detail}'"

    assert_eq "reload_refused=${refused} process_alive=${pid_alive}" \
        "reload_refused=yes process_alive=yes" \
        "reload on a unit without ExecReload must return non-zero and keep the process running (C02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_08.reload
    LOG_INFO "End to restore the test environment."
}

main "$@"
