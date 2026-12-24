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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   sched-oom 套件夹具：cgroup v2 层级、前台/后台探针、优先级读取。
#
# cgroup v2 是发行版的默认层次（v1 混挂不算通过，判红并把挂载原文带进证据）。
# 控制器文件不存在也判红：v2 存在却拿不到控制器，属于内核/发行版配置缺口。
# #############################################

source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_common.sh"
source "${OET_PATH}/testcases/lib/matrix_cgroup.sh"

W5_PROBE="${OET_PATH}/testcases/lib/w5_proc.py"
W5_CG=""
W5_PID=""
W5_PIDS=()
W5_CLK_TCK=$(getconf CLK_TCK 2>/dev/null)

# 控制器 -> 该控制器在子 cgroup 里必然存在的接口文件。
function w5_cg_file_for() {
    case $1 in
    cpu) printf 'cpu.weight' ;;
    memory) printf 'memory.max' ;;
    pids) printf 'pids.max' ;;
    cpuset) printf 'cpuset.cpus' ;;
    io) printf 'io.stat' ;;
    *) printf '' ;;
    esac
}

# w5_cg_up <name> <controller...>：建层级、开控制器并逐个核实接口文件。
function w5_cg_up() {
    local name=$1
    shift
    local controller file
    TEST_DIR=${TEST_DIR:-/tmp/ft_w5}
    mkdir -p "${TEST_DIR}"
    w5_require_tools python3 awk grep sleep
    cgroup_detect_version >/dev/null
    if [ "${CGROUP_VERSION}" != "2" ]; then
        LOG_ERROR "Precondition failed: these cases require the unified cgroup v2 hierarchy, stat -fc %T ${CGROUP_ROOT}='$(stat -fc %T "${CGROUP_ROOT}" 2>&1)' (v1 is a product configuration gap, not an environment limit)"
        exit 1
    fi
    for controller in "$@"; do
        if ! grep -qw -- "${controller}" "${CGROUP_ROOT}/cgroup.controllers" 2>/dev/null; then
            LOG_ERROR "Precondition failed: controller '${controller}' missing (cgroup.controllers='$(tr '\n' ' ' <"${CGROUP_ROOT}/cgroup.controllers" 2>&1)' cgroup.subtree_control='$(tr '\n' ' ' <"${CGROUP_ROOT}/cgroup.subtree_control" 2>&1)')"
            exit 1
        fi
        printf '+%s\n' "${controller}" >"${CGROUP_ROOT}/cgroup.subtree_control" 2>>"${TEST_DIR}/subtree.err"
    done
    cgroup_prepare "${name}"
    W5_CG="${CGROUP_ROOT}/${name}"
    for controller in "$@"; do
        file=$(w5_cg_file_for "${controller}")
        if [ -z "${file}" ] || [ ! -e "${W5_CG}/${file}" ]; then
            LOG_ERROR "Precondition failed: controller ${controller} is enabled at ${CGROUP_ROOT} but ${W5_CG}/${file:-<no-interface-file>} is missing (cgroup.controllers='$(tr '\n' ' ' <"${W5_CG}/cgroup.controllers" 2>&1)')"
            exit 1
        fi
    done
    LOG_INFO "w5_cg_up: ${W5_CG} controllers='$*'"
    return 0
}

# w5_cg_spawn <dir> <logfile> <cmd...>：把进程放进 cgroup 后后台跑，PID 放 W5_PID。
function w5_cg_spawn() {
    local dir=$1 log=$2
    shift 2
    bash -c 'echo $$ >"$1/cgroup.procs" || exit 126; shift; shift; exec "$@"' _ "${dir}" "${log}" "$@" \
        >"${log}" 2>&1 &
    W5_PID=$!
    W5_PIDS+=("${W5_PID}")
    LOG_INFO "w5_cg_spawn: pid=${W5_PID} log=${log} cmd='$*'"
    return 0
}

# w5_spawn <logfile> <cmd...>：不绑定 cgroup 的后台探针。
function w5_spawn() {
    local log=$1
    shift
    "$@" >"${log}" 2>&1 &
    W5_PID=$!
    W5_PIDS+=("${W5_PID}")
    LOG_INFO "w5_spawn: pid=${W5_PID} log=${log} cmd='$*'"
    return 0
}

function w5_reap() {
    local pid=$1
    [ -n "${pid}" ] || return 0
    kill -KILL "${pid}" >/dev/null 2>&1
    wait "${pid}" >/dev/null 2>&1
    return 0
}

function w5_reap_all() {
    local pid
    for pid in "${W5_PIDS[@]}"; do
        [ -n "${pid}" ] && w5_reap "${pid}"
    done
    W5_PIDS=()
    return 0
}

# 进程策略/优先级：/proc/<pid>/stat 在切掉 pid 与 comm 之后
# state 起算，nice=17、rt_priority=38、policy=39。
function w5_nice() {
    w5_stat_field "$1" 17
}

function w5_rtprio() {
    w5_stat_field "$1" 38
}

function w5_policy() {
    w5_stat_field "$1" 39
}

# memory.events 里某个计数器（oom / oom_kill / high / max）。
function w5_mem_event() {
    awk -v key="$1" '$1 == key {print $2}' "${W5_CG}/memory.events" 2>/dev/null
}

function w5_cg_cleanup() {
    w5_reap_all
    cgroup_cleanup
    W5_CG=""
    return 0
}

# 单个 CPU 上的可用时间（USER_HZ 刻度）→ 毫秒，用于 cpu.weight 比例判据。
function w5_cpu_usage_ms() {
    local dir=$1 usec
    usec=$(awk '/^usage_usec/ {print $2}' "${dir}/cpu.stat" 2>/dev/null)
    [ -n "${usec}" ] || usec=0
    printf '%s' $((usec / 1000))
}
