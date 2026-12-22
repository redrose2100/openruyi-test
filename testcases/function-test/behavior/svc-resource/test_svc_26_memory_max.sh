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
# @Desc   : svc-resource D01: MemoryMax=32M lands in memory.max and bounds memory.current
# @TC     : TC-FT-SVC-26

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
UNIT="oeft_svc_26.service"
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
Description=openruyi memory max fixture
[Service]
Type=simple
MemoryMax=32M
ExecStart=/usr/bin/sleep 600
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >"/tmp/oeft_svc_26.start" 2>&1
    start_rc=$?
    sleep 1
    max=$(cat "${CG}/memory.max" 2>/dev/null)
    current=$(cat "${CG}/memory.current" 2>/dev/null)
    unit_max=$(systemctl show -p MemoryMax --value "${UNIT}" 2>/dev/null)
    within="no"
    case "${current}" in
    '' | *[!0-9]*) ;;
    *) [ "${current}" -le 33554432 ] && within="yes" ;;
    esac
    LOG_INFO "start=${start_rc} memory.max=${max} memory.current=${current} unit MemoryMax=${unit_max}"

    assert_eq "memory_max=${max} within_limit=${within}" \
        "memory_max=33554432 within_limit=yes" \
        "MemoryMax=32M must be applied to memory.max and keep current usage under the cap (D01)"

    systemctl stop "${UNIT}" >/dev/null 2>&1
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_26.start
    LOG_INFO "End to restore the test environment."
}

main "$@"
