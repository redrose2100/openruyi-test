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
# @Desc   : svc-resource D02: a service over MemoryMax is OOM-killed and does not stay active
# @TC     : TC-FT-SVC-29

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
UNIT="oeft_svc_29.service"
CG="/sys/fs/cgroup/system.slice/${UNIT}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl python3
    remove_temp_unit "${UNIT}"
    if [ ! -f /sys/fs/cgroup/cgroup.controllers ]; then
        fixture_skip no_cgroup_v2 "missing /sys/fs/cgroup/cgroup.controllers"
    fi
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi oom fixture
[Service]
Type=simple
MemoryMax=32M
MemorySwapMax=0
ExecStart=/usr/bin/python3 -c "x = bytearray(128 * 1024 * 1024); print(len(x))"
Restart=no
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >"/tmp/oeft_svc_29.start" 2>&1
    oom_kill=0
    active_state="active"
    for _try in $(seq 1 40); do
        oom_kill=$(awk '/^oom_kill / {print $2}' "${CG}/memory.events" 2>/dev/null)
        case "${oom_kill}" in
        '' | *[!0-9]*) oom_kill=0 ;;
        esac
        active_state=$(systemctl show -p ActiveState --value "${UNIT}" 2>/dev/null)
        if [ "${oom_kill}" -ge 1 ] && [ "${active_state}" != "active" ]; then
            break
        fi
        sleep 0.5
    done
    result=$(systemctl show -p Result --value "${UNIT}" 2>/dev/null)
    LOG_INFO "oom_kill=${oom_kill} ActiveState=${active_state} Result=${result}"
    killed="no"
    [ "${oom_kill}" -ge 1 ] && [ "${active_state}" != "active" ] && killed="yes"

    counter_positive="no"
    [ "${oom_kill}" -ge 1 ] && counter_positive="yes"
    assert_eq "oom_counter=${counter_positive} service_killed=${killed}" \
        "oom_counter=yes service_killed=yes" \
        "a 128MiB allocation under MemoryMax=32M must be OOM-killed and stop the unit (D02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_29.start
    LOG_INFO "End to restore the test environment."
}

main "$@"
