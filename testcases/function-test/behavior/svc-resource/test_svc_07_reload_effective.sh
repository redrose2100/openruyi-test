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
# @Desc   : svc-resource C02: ExecReload really runs and reload keeps the same MainPID
# @TC     : TC-FT-SVC-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_07.service"
MARKER="/run/oeft_svc_07.reloaded"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    rm -f "${MARKER}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi reload fixture
[Service]
Type=simple
ExecStart=/usr/bin/sleep 600
ExecReload=/usr/bin/touch /run/oeft_svc_07.reloaded
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >/dev/null 2>&1
    pid_before=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)
    systemctl reload "${UNIT}" >"/tmp/oeft_svc_07.reload" 2>&1
    reload_rc=$?
    pid_after=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)
    marker="missing"
    [ -e "${MARKER}" ] && marker="present"
    pid_same="no"
    [ -n "${pid_before}" ] && [ "${pid_before}" = "${pid_after}" ] && pid_same="yes"

    assert_eq "reload=${reload_rc} marker=${marker} pid_same=${pid_same}" \
        "reload=0 marker=present pid_same=yes" \
        "systemctl reload must execute ExecReload without replacing the MainPID (C02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f "${MARKER}" /tmp/oeft_svc_07.reload
    LOG_INFO "End to restore the test environment."
}

main "$@"
