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
# @Desc   : svc-resource D01: CPUQuota=20% produces real CPU throttling (cpu.stat nr_throttled)
# @TC     : TC-FT-SVC-25

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
UNIT="oeft_svc_25.service"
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
Description=openruyi cpu quota fixture
[Service]
Type=simple
CPUQuota=20%
ExecStart=/bin/sh -c 'while :; do :; done'
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >"/tmp/oeft_svc_25.start" 2>&1
    start_rc=$?
    # 让进程至少跑满一个 CFS 周期；读 cpu.stat 的 nr_throttled 是"真的被限流"的证据。
    sleep 4
    quota=$(cat "${CG}/cpu.max" 2>/dev/null)
    nr_throttled=$(awk '/nr_throttled/ {print $2}' "${CG}/cpu.stat" 2>/dev/null)
    throttled_us=$(awk '/throttled_usec/ {print $2}' "${CG}/cpu.stat" 2>/dev/null)
    active_state=$(systemctl is-active "${UNIT}" 2>/dev/null)
    LOG_INFO "start=${start_rc} cpu.max='${quota}' nr_throttled=${nr_throttled} throttled_usec=${throttled_us} state=${active_state}"
    limited="no"
    case "${nr_throttled}" in
    '' | 0) ;;
    *) limited="yes" ;;
    esac

    assert_eq "throttled=${limited} active=${active_state}" \
        "throttled=yes active=active" \
        "CPUQuota=20% must throttle a busy loop (nr_throttled > 0) while the unit stays active (D01)"

    systemctl stop "${UNIT}" >/dev/null 2>&1
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_25.start
    LOG_INFO "End to restore the test environment."
}

main "$@"
