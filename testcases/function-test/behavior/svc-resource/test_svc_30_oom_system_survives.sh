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
# @Desc   : svc-resource D02: the system stays usable after an OOM kill of a service
# @TC     : TC-FT-SVC-30

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
UNIT="oeft_svc_30.service"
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
Description=openruyi oom system survival fixture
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

    systemctl start "${UNIT}" >/dev/null 2>&1
    # 等到节流/OOM 真正发生（memory.events 有 oom_kill）；最多 20s。
    oom_kill=0
    for _try in $(seq 1 40); do
        oom_kill=$(awk '/^oom_kill / {print $2}' "${CG}/memory.events" 2>/dev/null)
        case "${oom_kill}" in
        '' | *[!0-9]*) oom_kill=0 ;;
        esac
        [ "${oom_kill}" -ge 1 ] && break
        sleep 0.5
    done
    # 系统存活的证据：PID 1 还是 systemd，且 systemctl 仍能列出 unit。
    init_comm=$(cat /proc/1/comm 2>/dev/null)
    systemctl list-units --no-pager >"/tmp/oeft_svc_30.units" 2>&1
    ctl_rc=$?
    responsive="no"
    [ "${init_comm}" = "systemd" ] && [ "${ctl_rc}" -eq 0 ] && responsive="yes"
    LOG_INFO "oom_kill=${oom_kill} pid1=${init_comm} systemctl_rc=${ctl_rc}"

    assert_eq "oom_kill_counter_positive=$([ "${oom_kill:-0}" -ge 1 ] && echo yes || echo no) system_responsive=${responsive}" \
        "oom_kill_counter_positive=yes system_responsive=yes" \
        "after a cgroup OOM kill PID 1 must still be systemd and systemctl must work (D02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_30.units
    LOG_INFO "End to restore the test environment."
}

main "$@"
