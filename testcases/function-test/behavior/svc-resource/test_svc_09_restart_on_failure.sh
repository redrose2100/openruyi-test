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
# @Desc   : svc-resource C03: Restart=on-failure restarts a failing service (NRestarts>0)
# @TC     : TC-FT-SVC-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
UNIT="oeft_svc_09.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi restart on failure fixture
[Service]
Type=simple
ExecStart=/bin/false
Restart=on-failure
RestartSec=1
StartLimitBurst=100
StartLimitIntervalSec=60
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >/dev/null 2>&1
    restarts=0
    # 轮询到 NRestarts>=1 或 15s 超时；超时即失败，不用固定 sleep 掩盖慢启动。
    for _try in $(seq 1 30); do
        restarts=$(systemctl show -p NRestarts --value "${UNIT}" 2>/dev/null)
        case "${restarts}" in
        '' | *[!0-9]*) restarts=0 ;;
        esac
        [ "${restarts}" -ge 1 ] && break
        sleep 0.5
    done
    active_state=$(systemctl show -p ActiveState --value "${UNIT}" 2>/dev/null)
    LOG_INFO "NRestarts=${restarts} ActiveState=${active_state}"
    restarted="no"
    [ "${restarts}" -ge 1 ] && restarted="yes"

    assert_eq "restarted=${restarted}" \
        "restarted=yes" \
        "Restart=on-failure must increase NRestarts for a failing ExecStart (C03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
