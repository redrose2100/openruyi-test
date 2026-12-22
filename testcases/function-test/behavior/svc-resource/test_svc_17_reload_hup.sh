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
# @Desc   : svc-resource C02: ExecReload=/bin/kill -HUP $MAINPID delivers SIGHUP to the service
# @TC     : TC-FT-SVC-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=150
UNIT="oeft_svc_17.service"
SCRIPT="/usr/local/bin/oeft_svc_17.sh"
MARKER="/run/oeft_svc_17.hup"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    rm -f "${MARKER}"
    cat >"${SCRIPT}" <<'SCRIPT'
#!/bin/sh
trap 'printf hup >> /run/oeft_svc_17.hup' HUP
while true; do sleep 1; done
SCRIPT
    chmod 755 "${SCRIPT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi SIGHUP reload fixture
[Service]
Type=simple
ExecStart=/usr/local/bin/oeft_svc_17.sh
ExecReload=/bin/kill -HUP $MAINPID
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >/dev/null 2>&1
    pid_before=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)
    systemctl reload "${UNIT}" >"/tmp/oeft_svc_17.reload" 2>&1
    reload_rc=$?
    marker="missing"
    for _try in $(seq 1 20); do
        if [ -s "${MARKER}" ]; then
            marker="present"
            break
        fi
        sleep 0.2
    done
    pid_after=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)
    same_pid="no"
    [ -n "${pid_before}" ] && [ "${pid_before}" = "${pid_after}" ] && same_pid="yes"
    LOG_INFO "reload=${reload_rc} marker=${marker} pid ${pid_before} -> ${pid_after}"

    assert_eq "reload=${reload_rc} hup_received=${marker} pid_same=${same_pid}" \
        "reload=0 hup_received=present pid_same=yes" \
        "ExecReload must SIGHUP the running process without replacing it (C02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f "${SCRIPT}" "${MARKER}" /tmp/oeft_svc_17.reload
    LOG_INFO "End to restore the test environment."
}

main "$@"
