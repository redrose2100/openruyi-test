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
# @Desc   : svc-resource D01: TasksMax=8 caps pids.current even when the unit forks 20 children
# @TC     : TC-FT-SVC-27

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
UNIT="oeft_svc_27.service"
CG="/sys/fs/cgroup/system.slice/${UNIT}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    if [ ! -f /sys/fs/cgroup/cgroup.controllers ]; then
        fixture_skip no_cgroup_v2 "missing /sys/fs/cgroup/cgroup.controllers"
    fi
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi pids max fixture
[Service]
Type=simple
TasksMax=8
ExecStart=/bin/sh -c 'i=0; while [ $i -lt 20 ]; do sleep 60 & i=$((i+1)); done; wait'
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >"/tmp/oeft_svc_27.start" 2>&1
    start_rc=$?
    sleep 2
    max=$(cat "${CG}/pids.max" 2>/dev/null)
    current=$(cat "${CG}/pids.current" 2>/dev/null)
    events=$(grep -i 'max' "${CG}/pids.events" 2>/dev/null | tr '\n' ' ')
    within="no"
    case "${current}" in
    '' | *[!0-9]*) ;;
    *) [ "${current}" -le 8 ] && within="yes" ;;
    esac
    LOG_INFO "start=${start_rc} pids.max=${max} pids.current=${current} pids.events='${events}'"

    assert_eq "pids_max=${max} within_cap=${within}" \
        "pids_max=8 within_cap=yes" \
        "TasksMax=8 must cap pids.max and keep pids.current at or below 8 (D01)"

    systemctl stop "${UNIT}" >/dev/null 2>&1
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_27.start
    LOG_INFO "End to restore the test environment."
}

main "$@"
