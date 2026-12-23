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
# @Desc      :   Security test: /dev/kvm exists with mode 0660 root:kvm and the kvm module stack is loadable
# @TC        :   TC-SEC-CV-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_container_virt_08_kvm_device"

# 判据（生效值，不读 udev 规则文本）：
#   * /dev/kvm 必须存在，`stat -c '%a %U:%G'` 必须是 `660 root:kvm`；
#   * kvm 模块栈必须可用：/sys/module/kvm 存在（内建或已加载）；不存在时先 modprobe kvm，
#     仍不存在则判红并打印 `modinfo kvm` 原文与 lsmod 片段。
# 设备节点缺失时同样判红（模块在但 udev 没建 /dev/kvm 也是被测问题），并打印
#   /sys/class/misc/kvm 是否存在以区分"内核没暴露"与"用户态没建节点"。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读取 /dev/kvm 属主与做 modprobe (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mod_state=$(timeout 10 lsmod 2>/dev/null | awk '$1 ~ /^kvm/ { print $1 }' | tr '\n' ',')
    LOG_INFO "lsmod 中的 kvm 模块: '${mod_state:-<none>}'; /sys/module/kvm: $([ -d /sys/module/kvm ] && echo present || echo absent)"

    mod_ok=0
    if [ -d /sys/module/kvm ]; then
        mod_ok=1
    else
        timeout 60 modprobe kvm >"${TEST_DIR}/modprobe.out" 2>&1
        modprobe_rc=$?
        modprobe_out=$(tr '\n' '|' <"${TEST_DIR}/modprobe.out" | head -c 400)
        LOG_WARN "kvm 模块未加载, 执行 modprobe kvm: rc=${modprobe_rc} 输出='${modprobe_out}'"
        if [ -d /sys/module/kvm ]; then
            mod_ok=1
        else
            LOG_ERROR "kvm 模块不可用: modprobe kvm 后 /sys/module/kvm 仍不存在; lsmod: $(timeout 10 lsmod 2>/dev/null | grep -E '^kvm' | tr '\n' '|'); modinfo kvm: $(timeout 30 modinfo kvm 2>&1 | tr '\n' '|' | head -c 600); dnf list --available kernel-modules: $(timeout 60 dnf list --available kernel-modules 2>&1 | tail -n 3 | tr '\n' '|')"
        fi
    fi

    dev_present=0
    dev_attrs=""
    if [ -e /dev/kvm ]; then
        dev_present=1
        dev_attrs=$(timeout 10 stat -c '%a %U:%G' /dev/kvm 2>&1)
    fi
    misc_state=$([ -e /sys/class/misc/kvm ] && echo present || echo absent)
    LOG_INFO "/dev/kvm present=${dev_present} attrs='${dev_attrs}'; /sys/class/misc/kvm=${misc_state}"

    if [ "${dev_present}" -eq 0 ]; then
        LOG_ERROR "/dev/kvm 不存在: (期望字符设备存在, 实测 ls -l /dev/kvm: $(timeout 10 ls -l /dev/kvm 2>&1 | tr '\n' '|')); /sys/class/misc/kvm=${misc_state}; dev 目录 kvm 相关: $(timeout 10 ls -l /dev 2>/dev/null | grep -i kvm | tr '\n' '|')"
    elif [ "${dev_attrs}" != "660 root:kvm" ]; then
        LOG_ERROR "/dev/kvm 权限/属主不符: 实测 '${dev_attrs}' (期望 '660 root:kvm'); kvm 组: $(getent group kvm 2>&1 | tr '\n' '|')"
    fi

    [ "${mod_ok}" -eq 1 ] && [ "${dev_present}" -eq 1 ] && [ "${dev_attrs}" = "660 root:kvm" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=/dev/kvm 与 kvm 模块 expected 设备存在且 '660 root:kvm', /sys/module/kvm 存在 actual module_ok=${mod_ok} dev_present=${dev_present} attrs='${dev_attrs}' misc=${misc_state} lsmod='${mod_state:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 只卸掉本用例自己加载的模块：原本就在（或内建）时不动它。
    if [ -d /sys/module/kvm ] && [ -z "${mod_state}" ]; then
        LOG_INFO "kvm 模块由本用例 modprobe 加载, 但虚拟机监控程序正在使用时不卸载; 保留加载状态 (不做 rmmod, 避免影响并发用例)"
    fi
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
