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
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   function-test 共用状态快照：sysctl 值与 unit 的 active/enabled 状态。
#
# 用法（pre_test 里快照，post_test 里无条件还原）：
#   source "${OET_PATH}/testcases/lib/restore.sh"
#   snapshot_sysctl kernel.pid_max
#   snapshot_service sshd
#   restore_sysctl    # 不带参数=还原全部
#   restore_service
#
# 快照函数必须直接调用（不要用 $(...)）：登记数组在子 shell 里修改会被丢弃。
# 不依赖 bash 4 之外的特性：只用数组、参数展开与 while。
# #############################################

SYSCTL_KEYS=()
SYSCTL_VALUES=()

SERVICE_NAMES=()
SERVICE_ACTIVE=()
SERVICE_ENABLED=()

function snapshot_sysctl() {
    local key=$1
    local value
    local index=0

    # 同一个 key 快照两次时保留最早的原值，后面的覆盖会把"改过的值"当成原值。
    while [ "${index}" -lt "${#SYSCTL_KEYS[@]}" ]; do
        if [ "${SYSCTL_KEYS[${index}]}" = "${key}" ]; then
            return 0
        fi
        index=$((index + 1))
    done

    value=$(sysctl -n "${key}" 2>/dev/null)
    if [ -z "${value}" ]; then
        LOG_WARN "snapshot_sysctl: cannot read ${key}, will not restore it"
        return 1
    fi
    SYSCTL_KEYS+=("${key}")
    SYSCTL_VALUES+=("${value}")
    LOG_INFO "snapshot_sysctl: ${key}=${value}"
    return 0
}

function restore_sysctl() {
    local index=0
    local key value rc=0

    while [ "${index}" -lt "${#SYSCTL_KEYS[@]}" ]; do
        key=${SYSCTL_KEYS[${index}]}
        value=${SYSCTL_VALUES[${index}]}
        if ! sysctl -q -w "${key}=${value}" >/dev/null 2>&1; then
            LOG_WARN "restore_sysctl: sysctl -w ${key}=${value} failed"
            rc=1
        fi
        index=$((index + 1))
    done
    SYSCTL_KEYS=()
    SYSCTL_VALUES=()
    return "${rc}"
}

function snapshot_service() {
    local unit=$1
    local active="inactive"
    local enabled="disabled"
    local index=0

    while [ "${index}" -lt "${#SERVICE_NAMES[@]}" ]; do
        if [ "${SERVICE_NAMES[${index}]}" = "${unit}" ]; then
            return 0
        fi
        index=$((index + 1))
    done

    if systemctl is-active --quiet "${unit}" 2>/dev/null; then
        active="active"
    fi
    if systemctl is-enabled --quiet "${unit}" 2>/dev/null; then
        enabled="enabled"
    fi
    SERVICE_NAMES+=("${unit}")
    SERVICE_ACTIVE+=("${active}")
    SERVICE_ENABLED+=("${enabled}")
    LOG_INFO "snapshot_service: ${unit} active=${active} enabled=${enabled}"
    return 0
}

function restore_service() {
    local index=0
    local unit active enabled rc=0

    while [ "${index}" -lt "${#SERVICE_NAMES[@]}" ]; do
        unit=${SERVICE_NAMES[${index}]}
        active=${SERVICE_ACTIVE[${index}]}
        enabled=${SERVICE_ENABLED[${index}]}

        # 用例可能删掉了临时 unit：unit 不存在时不做任何事，也不当作还原失败。
        if systemctl list-unit-files "${unit}" >/dev/null 2>&1 ||
            [ "$(systemctl show -p LoadState --value "${unit}" 2>/dev/null)" != "not-found" ]; then
            if [ "${active}" = "active" ]; then
                systemctl start "${unit}" >/dev/null 2>&1 || rc=1
            else
                systemctl stop "${unit}" >/dev/null 2>&1 || rc=1
            fi
            if [ "${enabled}" = "enabled" ]; then
                systemctl enable "${unit}" >/dev/null 2>&1 || rc=1
            else
                systemctl disable "${unit}" >/dev/null 2>&1 || rc=1
            fi
        fi
        index=$((index + 1))
    done
    systemctl daemon-reload >/dev/null 2>&1
    SERVICE_NAMES=()
    SERVICE_ACTIVE=()
    SERVICE_ENABLED=()
    if [ "${rc}" -ne 0 ]; then
        LOG_WARN "restore_service: some units could not be restored to their snapshot state"
    fi
    return 0
}

# 挂载 / loop / cgroup 子目录快照：matrix 套件会临时改这三类系统状态，
# pre_test 里快照、post_test 里只回收"快照之后新增"的条目，避免误动既有对象。
# 只回收 /tmp 下的挂载与回环、以及调用方指定父目录下的 cgroup 子目录。
SNAPSHOT_MOUNTS_FILE=""
SNAPSHOT_LOOPS_FILE=""

function snapshot_mounts() {
    SNAPSHOT_MOUNTS_FILE=$(mktemp "${TMPDIR:-/tmp}/ftsnap_mounts.XXXXXX") || {
        LOG_ERROR "snapshot_mounts: mktemp failed"
        return 1
    }
    if ! findmnt -rno TARGET,SOURCE,FSTYPE >"${SNAPSHOT_MOUNTS_FILE}" 2>/dev/null; then
        LOG_ERROR "snapshot_mounts: findmnt failed, cannot snapshot mount table"
        return 1
    fi
    LOG_INFO "snapshot_mounts: $(wc -l <"${SNAPSHOT_MOUNTS_FILE}") entries"
    return 0
}

function restore_mounts() {
    local target source fstype entry rc=0
    if [ -z "${SNAPSHOT_MOUNTS_FILE}" ] || [ ! -r "${SNAPSHOT_MOUNTS_FILE}" ]; then
        LOG_WARN "restore_mounts: no snapshot, nothing restored"
        return 0
    fi
    while read -r target source fstype; do
        [ -n "${target}" ] || continue
        case "${target}" in
        /tmp/*) ;;
        *) continue ;;
        esac
        entry="${target} ${source} ${fstype}"
        grep -Fxq -- "${entry}" "${SNAPSHOT_MOUNTS_FILE}" && continue
        if mountpoint -q "${target}" 2>/dev/null; then
            umount -f "${target}" >/dev/null 2>&1 || umount -l "${target}" >/dev/null 2>&1
            if mountpoint -q "${target}" 2>/dev/null; then
                LOG_WARN "restore_mounts: ${target} is still mounted after umount"
                rc=1
            fi
        fi
    done < <(findmnt -rno TARGET,SOURCE,FSTYPE 2>/dev/null)
    rm -f "${SNAPSHOT_MOUNTS_FILE}"
    SNAPSHOT_MOUNTS_FILE=""
    return "${rc}"
}

function snapshot_loops() {
    SNAPSHOT_LOOPS_FILE=$(mktemp "${TMPDIR:-/tmp}/ftsnap_loops.XXXXXX") || {
        LOG_ERROR "snapshot_loops: mktemp failed"
        return 1
    }
    losetup -a >"${SNAPSHOT_LOOPS_FILE}" 2>/dev/null
    LOG_INFO "snapshot_loops: $(wc -l <"${SNAPSHOT_LOOPS_FILE}") entries"
    return 0
}

function restore_loops() {
    local line dev backing rc=0
    if [ -z "${SNAPSHOT_LOOPS_FILE}" ] || [ ! -r "${SNAPSHOT_LOOPS_FILE}" ]; then
        LOG_WARN "restore_loops: no snapshot, nothing restored"
        return 0
    fi
    while read -r line; do
        dev=${line%%:*}
        backing=${line#*\(}
        backing=${backing%\)}
        case "${backing}" in
        /tmp/*) ;;
        *) continue ;;
        esac
        grep -Fxq -- "${line}" "${SNAPSHOT_LOOPS_FILE}" && continue
        if [ -b "${dev}" ]; then
            losetup -d "${dev}" >/dev/null 2>&1
            if [ -b "${dev}" ]; then
                LOG_WARN "restore_loops: ${dev} (${backing}) is still attached"
                rc=1
            fi
        fi
    done < <(losetup -a 2>/dev/null)
    rm -f "${SNAPSHOT_LOOPS_FILE}"
    SNAPSHOT_LOOPS_FILE=""
    return "${rc}"
}

SNAPSHOT_CGROUP_PARENT=""
SNAPSHOT_CGROUP_CHILDREN=""

# 快照 parent 下的一级子目录；post_test 里删掉新增的那些（递归，仅空目录可删）。
function snapshot_cgroup_children() {
    local parent=$1
    SNAPSHOT_CGROUP_PARENT="${parent}"
    if [ ! -d "${parent}" ]; then
        LOG_WARN "snapshot_cgroup_children: ${parent} is not a directory"
        SNAPSHOT_CGROUP_PARENT=""
        return 1
    fi
    SNAPSHOT_CGROUP_CHILDREN=$(ls -1 "${parent}" 2>/dev/null | tr '\n' ' ')
    LOG_INFO "snapshot_cgroup_children: ${parent} -> ${SNAPSHOT_CGROUP_CHILDREN:-<empty>}"
    return 0
}

function _restore_cgroup_remove_tree() {
    local path=$1 child
    for child in "${path}"/*; do
        [ -d "${child}" ] && _restore_cgroup_remove_tree "${child}"
    done
    rmdir "${path}" >/dev/null 2>&1
    return 0
}

function restore_cgroup_children() {
    local parent=${SNAPSHOT_CGROUP_PARENT} entry
    if [ -z "${parent}" ] || [ ! -d "${parent}" ]; then
        LOG_WARN "restore_cgroup_children: no valid parent snapshot, nothing restored"
        return 0
    fi
    while read -r entry; do
        [ -n "${entry}" ] || continue
        case " ${SNAPSHOT_CGROUP_CHILDREN} " in
        *" ${entry} "*) continue ;;
        esac
        _restore_cgroup_remove_tree "${parent}/${entry}"
        if [ -d "${parent}/${entry}" ]; then
            LOG_WARN "restore_cgroup_children: ${parent}/${entry} still exists (tasks may be attached)"
        fi
    done < <(ls -1 "${parent}" 2>/dev/null)
    SNAPSHOT_CGROUP_PARENT=""
    SNAPSHOT_CGROUP_CHILDREN=""
    return 0
}

# 临时 unit 的统一清理：停止、禁用、删文件、daemon-reload，幂等。
function remove_temp_unit() {
    local unit=$1
    systemctl stop "${unit}" >/dev/null 2>&1
    systemctl disable "${unit}" >/dev/null 2>&1
    rm -f "/etc/systemd/system/${unit}" >/dev/null 2>&1
    systemctl daemon-reload >/dev/null 2>&1
    systemctl reset-failed "${unit}" >/dev/null 2>&1
    return 0
}
