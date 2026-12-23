#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   matrix signal 套件夹具：默认动作、trap 捕获、子进程继承、不可捕获性。
#
# 只起临时进程，不改系统配置；所有证据（rc、/proc/<pid>/stat 状态、handler 文件内容）
# 都保留在 TEST_DIR 里，失败消息直接引用实测值。post 统一回收遗留进程。
# #############################################

source "${OET_PATH}/testcases/lib/matrix_tools.sh"

SIG_PIDS=()
SIG_RC=""
SIG_STATE=""
SIG_HANDLER=""
SIG_DETAIL=""
SIG_PARENT_RC=""
SIG_CHILD_STATE=""
SIG_PARENT_STATE=""

function sig_add_pids() {
    local pid
    for pid in "$@"; do
        [ -n "${pid}" ] && SIG_PIDS+=("${pid}")
    done
}

# /proc/<pid>/stat 第 3 列：R/S/T/Z；进程已消失时输出 gone。
function sig_state() {
    local pid=$1 state
    if [ ! -r "/proc/${pid}/stat" ]; then
        printf 'gone'
        return 0
    fi
    state=$(awk '{print $3}' "/proc/${pid}/stat" 2>/dev/null)
    printf '%s' "${state:-unknown}"
}

function sig_wait_file() {
    local file=$1 limit=${2:-50} i=0
    while [ "${i}" -lt "${limit}" ]; do
        [ -s "${file}" ] && return 0
        sleep 0.1
        i=$((i + 1))
    done
    return 1
}

# 默认动作：sleep 收到 SIG 后按内核默认处置（终止/停止）。
function signal_default_run() {
    local sig=$1 pid
    set -m
    sleep 300 &
    pid=$!
    sig_add_pids "${pid}"
    kill -s "${sig}" "${pid}" >"${TEST_DIR}/kill.err" 2>&1
    SIG_STATE=""
    SIG_RC=""
    if [ "${sig}" = "STOP" ]; then
        sleep 0.3
        SIG_STATE=$(sig_state "${pid}")
        kill -CONT "${pid}" >/dev/null 2>&1
        kill -KILL "${pid}" >/dev/null 2>&1
        wait "${pid}" >/dev/null 2>&1
    else
        wait "${pid}" >/dev/null 2>&1
        SIG_RC=$?
        SIG_STATE=$(sig_state "${pid}")
    fi
    set +m
    LOG_INFO "signal_default_run: sig=${sig} rc=${SIG_RC:-<none>} state=${SIG_STATE}"
    return 0
}

# 被 trap 捕获：子 shell 装 handler，信号到达后写文件并 exit 0。
# KILL/STOP 无法安装 handler，进程按默认动作终止/停止，handler 文件保持缺失。
function signal_trap_run() {
    local sig=$1 file="${TEST_DIR}/trap.out" ready="${TEST_DIR}/trap.ready" pid rc
    rm -f "${file}" "${ready}"
    set -m
    bash -c 'trap "printf caught > \"$1\"; exit 0" '"${sig}"'; printf ready > "$2"; while :; do sleep 0.05; done' \
        _ "${file}" "${ready}" >"${TEST_DIR}/trap.log" 2>&1 &
    pid=$!
    sig_add_pids "${pid}"
    SIG_DETAIL=""
    if ! sig_wait_file "${ready}" 50; then
        SIG_DETAIL="handler process did not become ready: $(matrix_evidence "${TEST_DIR}/trap.log")"
    fi
    kill -s "${sig}" "${pid}" >"${TEST_DIR}/kill.err" 2>&1
    sleep 0.5
    SIG_HANDLER=$(cat "${file}" 2>/dev/null)
    SIG_STATE=$(sig_state "${pid}")
    if [ "${SIG_STATE}" = "gone" ]; then
        wait "${pid}" >/dev/null 2>&1
        SIG_RC=$?
    else
        SIG_RC=""
        kill -KILL "${pid}" >/dev/null 2>&1
        wait "${pid}" >/dev/null 2>&1
    fi
    set +m
    LOG_INFO "signal_trap_run: sig=${sig} handler='${SIG_HANDLER:-<none>}' rc=${SIG_RC:-<none>} state=${SIG_STATE}"
    return 0
}

# 子进程不继承父进程的 trap：父 shell 捕获 SIG，外部子进程收到同一信号时按默认动作处置。
function signal_child_run() {
    local sig=$1 dir="${TEST_DIR}" parent child rc
    rm -f "${dir}/child.pid" "${dir}/child.rc" "${dir}/parent.handler"
    set -m
    bash -c 'trap "printf parent > \"$1/parent.handler\"; exit 7" '"${sig}"'
sleep 300 & echo $! > "$1/child.pid"
wait $!; echo $? > "$1/child.rc"
sleep 300' _ "${dir}" >"${dir}/parent.log" 2>&1 &
    parent=$!
    sig_add_pids "${parent}"
    if ! sig_wait_file "${dir}/child.pid" 50; then
        SIG_DETAIL="parent did not report child pid: $(matrix_evidence "${dir}/parent.log")"
    fi
    child=$(cat "${dir}/child.pid" 2>/dev/null)
    SIG_RC=""
    SIG_STATE=""
    if [ -n "${child}" ]; then
        kill -s "${sig}" "${child}" >"${dir}/child.kill.err" 2>&1
        if [ "${sig}" = "STOP" ]; then
            sleep 0.3
            SIG_CHILD_STATE=$(sig_state "${child}")
            SIG_STATE=${SIG_CHILD_STATE}
            kill -CONT "${child}" >/dev/null 2>&1
            kill -KILL "${child}" >/dev/null 2>&1
        fi
        sig_wait_file "${dir}/child.rc" 50 >/dev/null 2>&1
        SIG_RC=$(cat "${dir}/child.rc" 2>/dev/null)
    fi
    kill -s "${sig}" "${parent}" >"${dir}/parent.kill.err" 2>&1
    if [ "${sig}" = "STOP" ]; then
        sleep 0.3
        SIG_PARENT_STATE=$(sig_state "${parent}")
        kill -CONT "${parent}" >/dev/null 2>&1
        kill -KILL "${parent}" >/dev/null 2>&1
    else
        sig_wait_file "${dir}/parent.handler" 30 >/dev/null 2>&1
        sleep 0.3
    fi
    if [ "$(sig_state "${parent}")" = "gone" ]; then
        wait "${parent}" >/dev/null 2>&1
        SIG_PARENT_RC=$?
    else
        kill -KILL "${parent}" >/dev/null 2>&1
        wait "${parent}" >/dev/null 2>&1
        SIG_PARENT_RC=$?
    fi
    SIG_HANDLER=$(cat "${dir}/parent.handler" 2>/dev/null)
    set +m
    LOG_INFO "signal_child_run: sig=${sig} child_rc=${SIG_RC:-<none>} child_state=${SIG_CHILD_STATE:-<none>} parent_rc=${SIG_PARENT_RC:-<none>} parent_state=${SIG_PARENT_STATE:-<none>} handler='${SIG_HANDLER:-<none>}'"
    return 0
}

# 可捕获性：trap '' 对可捕获信号生效（进程存活），KILL/STOP 安装失败并按默认动作处置。
function signal_ignore_run() {
    local sig=$1 ready="${TEST_DIR}/ignore.ready" pid rc install="ok"
    rm -f "${ready}" "${TEST_DIR}/ignore.err"
    set -m
    bash -c 'if ! trap "" '"${sig}"' 2>"$1/ignore.err"; then exit 90; fi; printf ready > "$1/ignore.ready"; sleep 300' \
        _ "${TEST_DIR}" >"${TEST_DIR}/ignore.log" 2>&1 &
    pid=$!
    sig_add_pids "${pid}"
    SIG_DETAIL=""
    if ! sig_wait_file "${ready}" 50; then
        sleep 0.3
        SIG_STATE=$(sig_state "${pid}")
        if [ "${SIG_STATE}" = "gone" ]; then
            wait "${pid}" >/dev/null 2>&1
            SIG_RC=$?
            install="failed"
        else
            SIG_RC=""
            install="ok"
        fi
        SIG_DETAIL=$(matrix_evidence "${TEST_DIR}/ignore.err")
        set +m
        LOG_INFO "signal_ignore_run: sig=${sig} install=${install} rc=${SIG_RC:-<none>} state=${SIG_STATE} detail='${SIG_DETAIL}'"
        return 0
    fi
    kill -s "${sig}" "${pid}" >"${TEST_DIR}/ignore.kill.err" 2>&1
    sleep 0.5
    SIG_STATE=$(sig_state "${pid}")
    if [ "${SIG_STATE}" = "gone" ]; then
        wait "${pid}" >/dev/null 2>&1
        SIG_RC=$?
    else
        SIG_RC=""
        kill -KILL "${pid}" >/dev/null 2>&1
        wait "${pid}" >/dev/null 2>&1
    fi
    set +m
    LOG_INFO "signal_ignore_run: sig=${sig} install=${install} rc=${SIG_RC:-<none>} state=${SIG_STATE}"
    return 0
}

function signal_cleanup() {
    local pid
    for pid in "${SIG_PIDS[@]}"; do
        kill -KILL "${pid}" >/dev/null 2>&1
        kill -CONT "${pid}" >/dev/null 2>&1
        wait "${pid}" >/dev/null 2>&1
    done
    SIG_PIDS=()
    rm -rf "${TEST_DIR}"
    return 0
}
