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
# @Desc   : svc-resource C03: StartLimitBurst stops the restart loop and leaves the unit failed
# @TC     : TC-FT-SVC-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
UNIT="oeft_svc_11.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    # 每 1s 失败一次，2 次后触发 start limit；窗口 10s 内不再拉起。
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi restart limit fixture
[Service]
Type=simple
ExecStart=/bin/false
Restart=on-failure
RestartSec=1
StartLimitBurst=2
StartLimitIntervalSec=10
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >/dev/null 2>&1
    restarts=0
    failed=0
    for _try in $(seq 1 30); do
        restarts=$(systemctl show -p NRestarts --value "${UNIT}" 2>/dev/null)
        active_state=$(systemctl show -p ActiveState --value "${UNIT}" 2>/dev/null)
        case "${restarts}" in
        '' | *[!0-9]*) restarts=0 ;;
        esac
        if [ "${active_state}" = "failed" ] && [ "${restarts}" -ge 2 ]; then
            failed=1
            break
        fi
        sleep 0.5
    done
    # 再等 3s 确认没有第 4 次拉起（restart 循环真的停了）。
    sleep 3
    restarts_later=$(systemctl show -p NRestarts --value "${UNIT}" 2>/dev/null)
    stopped="no"
    [ "${restarts_later}" = "${restarts}" ] && stopped="yes"
    enough="no"
    case "${restarts}" in
    '' | *[!0-9]*) ;;
    *) [ "${restarts}" -ge 2 ] && enough="yes" ;;
    esac
    LOG_INFO "NRestarts=${restarts} later=${restarts_later} ActiveState=${active_state}"

    assert_eq "reached_failed=${failed} restarts_at_least_burst=${enough} stopped=${stopped}" \
        "reached_failed=1 restarts_at_least_burst=yes stopped=yes" \
        "StartLimitBurst=2 must stop the restart loop with the unit failed (C03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
