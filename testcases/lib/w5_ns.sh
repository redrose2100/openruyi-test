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
# @Desc      :   ns-unshare 套件夹具：命名空间 inode、SysV IPC 计数、非 root 用户降权。
#
# 判定一律"同一份观测量在两个命名空间里的值不同/相同"，不看 unshare 的退出码本身。
# 需要非特权用户的用例走 setpriv，避免 root 在外层就能写任何文件而掩盖 USER NS 语义。
# #############################################

source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_common.sh"

W5_UNSHARE_BIN="unshare"

# 当前进程某个命名空间的 inode 号（/proc/self/ns/<name> 的链接目标）。
function w5_ns_inode() {
    readlink "/proc/self/ns/$1" 2>/dev/null
}

# 指定 PID 的命名空间 inode。
function w5_ns_inode_of() {
    readlink "/proc/$1/ns/$2" 2>/dev/null
}

# SysV IPC 对象数（内核接口 /proc/sysvipc/<kind>，去掉表头）。
function w5_sysvipc_lines() {
    local file="/proc/sysvipc/$1"
    if [ ! -r "${file}" ]; then
        printf '%s' -1
        return 0
    fi
    printf '%s' $(( $(wc -l <"${file}") - 1 ))
}

# 非 root 身份跑一段命令：setpriv 降权后再进入新的用户命名空间。
function w5_as_nobody() {
    setpriv --reuid=nobody --regid=nogroup --clear-groups "$@"
}

# 用户命名空间能否创建；不能创建是内核/配置缺口，判红并带原文。
function w5_user_ns_required() {
    local out rc
    out=$(unshare --user true 2>&1)
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: unshare --user true rc=${rc} output='${out}' (user.max_user_namespaces='$(cat /proc/sys/user/max_user_namespaces 2>&1)')"
        exit 1
    fi
    return 0
}

# 时间命名空间是可选能力：只有"本内核没有该特性"才允许跳过。
function w5_require_time_ns() {
    local out rc
    out=$(unshare --time true 2>&1)
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        w5_skip no-time-namespace "unshare --time true rc=${rc} output='${out}'"
    fi
    return 0
}
