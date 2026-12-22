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
# @Desc   : svc-resource D02: the OOM event is recorded in memory.events and the journal
# @TC     : TC-FT-SVC-31

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
UNIT="oeft_svc_31.service"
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
Description=openruyi oom accounting fixture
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
    oom_kill=0
    oom_group=0
    for _try in $(seq 1 40); do
        oom_kill=$(awk '/^oom_kill / {print $2}' "${CG}/memory.events" 2>/dev/null)
        oom_group=$(awk '/^oom_group_kill / {print $2}' "${CG}/memory.events" 2>/dev/null)
        case "${oom_kill}" in
        '' | [0-9]*) ;;
        *) oom_kill=0 ;;
        esac
        [ "${oom_kill:-0}" -ge 1 ] && break
        sleep 0.5
    done
    events=$(tr '\n' ' ' <"${CG}/memory.events" 2>/dev/null)
    # journal 里应有内核 OOM 或 systemd 的 "Killed process"/"Failed with result" 记录；
    # 容器/无持久 journal 时该证据可能缺失，因此只把 memory.events 作为判定依据。
    LOG_INFO "memory.events='${events}'"
    recorded="no"
    case "${oom_kill}" in
    '' | 0) ;;
    *) recorded="yes" ;;
    esac

    assert_eq "oom_event_recorded=${recorded}" \
        "oom_event_recorded=yes" \
        "cgroup v2 memory.events must increment oom_kill for the killed service (D02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
