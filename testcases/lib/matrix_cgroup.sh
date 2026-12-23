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
# @Desc      :   matrix cgroup 套件夹具：版本探测、临时层级、任务迁移、临时 unit。
#
# v1/v2 的差异只在"文件在哪、叫什么"，用例里的判定各自写死；
# 这里只提供不改变判定语义的准备与回收。控制器不可用属于产品缺口，判红。
# #############################################

source "${OET_PATH}/testcases/lib/restore.sh"
source "${OET_PATH}/testcases/lib/matrix_tools.sh"

CGROUP_ROOT="/sys/fs/cgroup"
CGROUP_VERSION=""
CGROUP_DIRS=()
CGROUP_PIDS=()
CGROUP_UNIT=""
CGROUP_RUN_LOG="${TEST_DIR:-/tmp}/run.log"

# cgroup v2 用 cgroup2fs，v1 是 tmpfs 上的多个子系统挂载。
function cgroup_detect_version() {
    local magic
    magic=$(stat -fc %T "${CGROUP_ROOT}" 2>/dev/null)
    case "${magic}" in
    cgroup2fs) CGROUP_VERSION=2 ;;
    tmpfs) CGROUP_VERSION=1 ;;
    *) CGROUP_VERSION="" ;;
    esac
    LOG_INFO "cgroup_detect_version: stat -fc %T ${CGROUP_ROOT} = '${magic}' -> v${CGROUP_VERSION:-unknown}"
    printf '%s\n' "${magic}"
}

function cgroup_require_version() {
    local want=$1 magic
    magic=$(cgroup_detect_version)
    if [ "${CGROUP_VERSION}" != "${want}" ]; then
        LOG_ERROR "Precondition failed: expected cgroup v${want}, stat -fc %T ${CGROUP_ROOT} = '${magic}' (ls: $(ls -1 "${CGROUP_ROOT}" 2>&1 | tr '\n' ' '))"
        exit 1
    fi
    return 0
}

# cgroup_prepare <name>：建 /sys/fs/cgroup/<name> 并登记；父层先开控制器委派。
function cgroup_prepare() {
    local name=$1 controller=${2-}
    TEST_DIR=${TEST_DIR:-/tmp/ft_matrix_cgroup}
    matrix_require_tools lsblk systemctl awk grep date seq
    mkdir -p "${TEST_DIR}"
    if ! snapshot_cgroup_children "${CGROUP_ROOT}"; then
        LOG_ERROR "Precondition failed: cannot snapshot ${CGROUP_ROOT}"
        exit 1
    fi
    if [ "${CGROUP_VERSION}" = "2" ] && [ -n "${controller}" ]; then
        if ! grep -qw -- "${controller}" "${CGROUP_ROOT}/cgroup.controllers" 2>/dev/null; then
            LOG_ERROR "Precondition failed: controller '${controller}' missing (cgroup.controllers='$(tr '\n' ' ' <"${CGROUP_ROOT}/cgroup.controllers" 2>&1)', cgroup.subtree_control='$(tr '\n' ' ' <"${CGROUP_ROOT}/cgroup.subtree_control" 2>&1)')"
            exit 1
        fi
        printf '+%s\n' "${controller}" >"${CGROUP_ROOT}/cgroup.subtree_control" 2>"${TEST_DIR}/subtree.err" ||
            LOG_WARN "cgroup_prepare: enabling ${controller} in subtree_control failed: $(tr '\n' ' ' <"${TEST_DIR}/subtree.err")"
    fi
    mkdir -p "${CGROUP_ROOT}/${name}" || {
        LOG_ERROR "Precondition failed: mkdir ${CGROUP_ROOT}/${name} failed"
        exit 1
    }
    CGROUP_DIRS+=("${CGROUP_ROOT}/${name}")
    LOG_INFO "cgroup_prepare: ${CGROUP_ROOT}/${name} (controller=${controller:-none})"
    return 0
}

# cgroup_add_pid <dir> <pid>：v2 写 cgroup.procs，v1 逐控制器写 tasks。
function cgroup_add_pid() {
    local dir=$1 pid=$2 entry
    if [ "${CGROUP_VERSION}" = "2" ]; then
        printf '%s\n' "${pid}" >"${dir}/cgroup.procs" 2>"${TEST_DIR}/add.err" || {
            LOG_ERROR "cgroup_add_pid: echo ${pid} > ${dir}/cgroup.procs failed: $(tr '\n' ' ' <"${TEST_DIR}/add.err")"
            return 1
        }
        return 0
    fi
    for entry in "${dir}"/*/tasks; do
        [ -w "${entry}" ] || continue
        printf '%s\n' "${pid}" >"${entry}" 2>/dev/null || true
    done
    return 0
}

# cgroup_run <dir> <cmd...>：把命令放进 cgroup 后执行，返回其退出码。
function cgroup_run() {
    local dir=$1
    shift
    if [ "${CGROUP_VERSION}" = "2" ]; then
        bash -c 'echo $$ >"$1/cgroup.procs" || exit 126; shift; exec "$@"' _ "${dir}" "$@" >"${CGROUP_RUN_LOG}" 2>&1
        return $?
    fi
    bash -c 'p=$$; for f in "$1"/*/tasks; do [ -w "$f" ] && echo $p >"$f"; done; shift; exec "$@"' _ "${dir}" "$@" >"${CGROUP_RUN_LOG}" 2>&1
    return $?
}

# cgroup_spawn <dir> <cmd...>：后台跑，PID 放 CGROUP_PID；调用方负责 kill/wait。
function cgroup_spawn() {
    local dir=$1
    shift
    if [ "${CGROUP_VERSION}" = "2" ]; then
        bash -c 'echo $$ >"$1/cgroup.procs" || exit 126; shift; exec "$@"' _ "${dir}" "$@" >"${CGROUP_RUN_LOG}" 2>&1 &
        CGROUP_PID=$!
    else
        bash -c 'p=$$; for f in "$1"/*/tasks; do [ -w "$f" ] && echo $p >"$f"; done; shift; exec "$@"' _ "${dir}" "$@" >"${CGROUP_RUN_LOG}" 2>&1 &
        CGROUP_PID=$!
    fi
    CGROUP_PIDS+=("${CGROUP_PID}")
    return 0
}

# 临时 systemd 单元：Type=simple，ExecStart=/bin/sleep 300，主进程留在本单元
# 的 cgroup 里；返回后 CGROUP_UNIT / CGROUP_UNIT_PID 可用。
function cgroup_temp_unit_start() {
    local name=$1
    CGROUP_UNIT="${name}.service"
    printf '[Unit]\nDescription=matrix cgroup unit\n[Service]\nType=simple\nExecStart=/bin/sleep 300\n[Install]\nWantedBy=multi-user.target\n' \
        >"/etc/systemd/system/${CGROUP_UNIT}" || {
        LOG_ERROR "Precondition failed: cannot write /etc/systemd/system/${CGROUP_UNIT}"
        exit 1
    }
    systemctl daemon-reload >/dev/null 2>&1
    snapshot_service "${CGROUP_UNIT}"
    if ! systemctl start "${CGROUP_UNIT}" >"${TEST_DIR}/unit-start.log" 2>&1; then
        LOG_ERROR "Precondition failed: systemctl start ${CGROUP_UNIT} failed: $(tr '\n' ' ' <"${TEST_DIR}/unit-start.log")"
        exit 1
    fi
    CGROUP_UNIT_PID=$(systemctl show -p MainPID --value "${CGROUP_UNIT}" 2>/dev/null)
    if [ -z "${CGROUP_UNIT_PID}" ] || [ "${CGROUP_UNIT_PID}" = "0" ]; then
        LOG_ERROR "Precondition failed: ${CGROUP_UNIT} has no MainPID (systemctl show output='$(systemctl show -p MainPID "${CGROUP_UNIT}" 2>&1 | tr '\n' ' ')')"
        exit 1
    fi
    LOG_INFO "cgroup_temp_unit_start: ${CGROUP_UNIT} pid=${CGROUP_UNIT_PID}"
    return 0
}

function cgroup_cleanup() {
    local pid dir
    for pid in "${CGROUP_PIDS[@]}"; do
        [ -n "${pid}" ] && kill -KILL "${pid}" >/dev/null 2>&1
        [ -n "${pid}" ] && wait "${pid}" >/dev/null 2>&1
    done
    CGROUP_PIDS=()
    if [ -n "${CGROUP_UNIT}" ]; then
        remove_temp_unit "${CGROUP_UNIT}"
        CGROUP_UNIT=""
    fi
    if [ "${CGROUP_VERSION}" = "2" ]; then
        # 先把残留任务迁回根，否则目录删不掉。
        for dir in "${CGROUP_DIRS[@]}"; do
            [ -d "${dir}" ] || continue
            if [ -s "${dir}/cgroup.procs" ]; then
                while read -r pid; do
                    [ -n "${pid}" ] && printf '%s\n' "${pid}" >"${CGROUP_ROOT}/cgroup.procs" 2>/dev/null
                done <"${dir}/cgroup.procs"
            fi
        done
    fi
    for dir in "${CGROUP_DIRS[@]}"; do
        [ -d "${dir}" ] && _restore_cgroup_remove_tree "${dir}"
        [ -d "${dir}" ] && LOG_WARN "cgroup_cleanup: ${dir} still exists"
    done
    CGROUP_DIRS=()
    if [ -n "${SNAPSHOT_CGROUP_PARENT}" ]; then
        restore_cgroup_children
    fi
    rm -rf "${TEST_DIR}"
    return 0
}
