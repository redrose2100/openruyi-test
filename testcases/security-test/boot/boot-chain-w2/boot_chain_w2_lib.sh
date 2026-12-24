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
# @Desc   : boot-chain-w2 域私有 helper：读取运行内核的构建配置。
#           不是用例脚本（_lib.sh 后缀被 check_suite_cases.py 排除）。
#           本文件不放 CHECK_RESULT：判定只写在用例里。
# #############################################

# 运行内核的配置文件路径。镜像可以结构性地不提供 config（openRuyi 7.3.6 实测
# /boot 下没有 config-$(uname -r)，/proc/config.gz 也不存在），这不是被测缺陷，
# 所以这里只做探测、不退出：BCW2_CONFIG_AVAILABLE=0 时 bcw2_config_get 返回空。
BCW2_CONFIG_FILE=""
BCW2_CONFIG_GZ=0
BCW2_CONFIG_AVAILABLE=0

function bcw2_require_config() {
    local krel
    krel=$(uname -r 2>/dev/null)
    if [ -z "${krel}" ]; then
        LOG_INFO "CONFIG_SOURCE=unavailable (uname -r 为空)"
        BCW2_CONFIG_AVAILABLE=0
        return 0
    fi
    if [ -r "/boot/config-${krel}" ]; then
        BCW2_CONFIG_FILE="/boot/config-${krel}"
        BCW2_CONFIG_GZ=0
        BCW2_CONFIG_AVAILABLE=1
        LOG_INFO "CONFIG_SOURCE=file ${BCW2_CONFIG_FILE} (running=${krel})"
    elif [ -r /proc/config.gz ]; then
        BCW2_CONFIG_FILE="/proc/config.gz"
        BCW2_CONFIG_GZ=1
        BCW2_CONFIG_AVAILABLE=1
        LOG_INFO "CONFIG_SOURCE=proc-gz /proc/config.gz (running=${krel})"
    else
        BCW2_CONFIG_AVAILABLE=0
        LOG_INFO "CONFIG_SOURCE=unavailable (期望 /boot/config-${krel} 或 /proc/config.gz, 实测都没有); /boot 内容: $(ls /boot 2>&1 | tr '\n' ' ' | head -c 300)"
    fi
    return 0
}

# 无 config 且无运行期等价证据时跳过的唯一入口：exit 255 + 独立 skip_reason 行。
# 只用于"本镜像结构性不提供配置来源"，不得用来掩盖产品缺陷。
function bcw2_skip_without_config() {
    if [ "${BCW2_CONFIG_AVAILABLE}" -eq 1 ]; then
        return 0
    fi
    LOG_WARN "SKIP: 运行内核不提供 /proc/config.gz 与 /boot/config-$(uname -r)，且该判定没有运行期等价证据"
    printf 'skip_reason=no-kernel-config-source\n'
    exit 255
}

# 取配置项取值；未设置的项打印空。
# 参数: $1=键名（如 CONFIG_MODULE_SIG_FORCE）
function bcw2_config_get() {
    local key=$1
    if [ "${BCW2_CONFIG_AVAILABLE}" -eq 0 ] || [ -z "${BCW2_CONFIG_FILE}" ]; then
        printf ''
        return 0
    fi
    if [ "${BCW2_CONFIG_GZ}" -eq 1 ]; then
        timeout 30 zcat "${BCW2_CONFIG_FILE}" 2>/dev/null | awk -F= -v k="${key}" '$1==k {v=$2; gsub(/^"|"$/, "", v); print v; exit}'
    else
        timeout 30 awk -F= -v k="${key}" '$1==k {v=$2; gsub(/^"|"$/, "", v); print v; exit}' "${BCW2_CONFIG_FILE}" 2>/dev/null
    fi
}

# 已加载模块名清单（去掉 lsmod 表头与 Used-by 列）。
function bcw2_loaded_modules() {
    timeout 30 awk 'NR>1 {print $1}' /proc/modules 2>/dev/null
}

# 当前 taint 标志位（/proc/sys/kernel/tainted）。
function bcw2_taint_flags() {
    timeout 10 cat /proc/sys/kernel/tainted 2>/dev/null | tr -d '[:space:]'
}
