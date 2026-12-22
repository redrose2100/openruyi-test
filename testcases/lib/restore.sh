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
