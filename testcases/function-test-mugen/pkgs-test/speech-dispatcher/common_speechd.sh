#!/usr/bin/bash
# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
#####################################
# @Desc  : Shared assertions for the speech-dispatcher CLI options.
#####################################

# Assert a speech-dispatcher invocation: rc=0, the "starting" marker, and that
# the daemon is really up afterwards (process present, or the packaged
# speech-dispatcherd.service active). Prints the captured output tail on failure.
# Usage: speechd_assert <label> <command...>
function speechd_assert() {
    local label=$1
    local dump rc grc
    shift 1
    dump=$(mktemp)
    "$@" >"${dump}" 2>&1; rc=$?
    CHECK_RESULT "${rc}" 0 0 "${label}: speech-dispatcher exited non-zero"
    grep -q "starting" "${dump}"; grc=$?
    if [ "${rc}" -ne 0 ] || [ "${grc}" -ne 0 ]; then
        tail -c 20000 "${dump}"
    fi
    CHECK_RESULT "${grc}" 0 0 "${label}: speech-dispatcher did not print starting"
    local daemon_up=0
    # /proc/<pid>/comm 只保留前 15 个字符（"speech-dispatch"），按全名比对永远
    # 落空；这里改成按 comm 前缀或 cmdline 匹配。
    if [ -n "$(proc_pids_by_name speech-dispatch)" ] || \
        [ -n "$(proc_pids_by_cmdline speech-dispatcher)" ] || \
        systemctl is-active --quiet speech-dispatcherd.service; then
        daemon_up=1
    fi
    CHECK_RESULT "${daemon_up}" 1 0 "${label}: no running speech-dispatcher daemon after start"
    rm -f "${dump}"
}
