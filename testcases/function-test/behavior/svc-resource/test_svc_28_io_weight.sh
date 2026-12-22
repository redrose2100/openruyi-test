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
# @Desc   : svc-resource D01: IOWeight=100 is programmed into the unit's io.weight
# @TC     : TC-FT-SVC-28

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=150
UNIT="oeft_svc_28.service"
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
Description=openruyi io weight fixture
[Service]
Type=simple
IOWeight=100
ExecStart=/usr/bin/sleep 600
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >"/tmp/oeft_svc_28.start" 2>&1
    start_rc=$?
    sleep 1
    io_weight=$(cat "${CG}/io.weight" 2>/dev/null | tr '\n' ' ')
    unit_weight=$(systemctl show -p IOWeight --value "${UNIT}" 2>/dev/null)
    programmed="no"
    case "${io_weight}" in
    *100*) programmed="yes" ;;
    esac
    LOG_INFO "start=${start_rc} io.weight='${io_weight}' unit IOWeight=${unit_weight}"
    if [ -z "${io_weight}" ]; then
        fixture_skip no_io_controller "io.weight absent for ${UNIT} (controllers: $(cat /sys/fs/cgroup/cgroup.controllers 2>/dev/null | tr '\n' ' '))"
    fi

    assert_eq "io_weight=${programmed} unit_value=${unit_weight}" \
        "io_weight=yes unit_value=100" \
        "IOWeight=100 must appear in the unit cgroup io.weight (D01)"

    systemctl stop "${UNIT}" >/dev/null 2>&1
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_28.start
    LOG_INFO "End to restore the test environment."
}

main "$@"
