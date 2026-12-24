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

# 运行内核的配置文件路径。取不到时判红：发行版内核必须随包提供 config
# （/boot/config-$(uname -r) 或 /proc/config.gz），否则无法核对构建选项。
# 结果写进全局 BCW2_CONFIG_FILE（可能是 /proc/config.gz，读取方式不同）。
BCW2_CONFIG_FILE=""
BCW2_CONFIG_GZ=0

function bcw2_require_config() {
    local krel
    krel=$(uname -r 2>/dev/null)
    if [ -z "${krel}" ]; then
        LOG_ERROR "前置缺失: uname -r 为空 (期望运行内核版本可读, 实测空)"
        exit 1
    fi
    if [ -r "/boot/config-${krel}" ]; then
        BCW2_CONFIG_FILE="/boot/config-${krel}"
        BCW2_CONFIG_GZ=0
    elif [ -r /proc/config.gz ]; then
        BCW2_CONFIG_FILE="/proc/config.gz"
        BCW2_CONFIG_GZ=1
    else
        LOG_ERROR "前置缺失: 找不到运行内核 ${krel} 的构建配置 (期望 /boot/config-${krel} 或 /proc/config.gz 可读, 实测都没有); /boot 内容: $(ls /boot 2>&1 | tr '\n' ' ' | head -c 300)"
        exit 1
    fi
    LOG_INFO "内核配置来源 ${BCW2_CONFIG_FILE} (running=$(uname -r))"
}

# 取配置项取值；未设置的项打印空。
# 参数: $1=键名（如 CONFIG_MODULE_SIG_FORCE）
function bcw2_config_get() {
    local key=$1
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
