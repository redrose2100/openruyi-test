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
# @Desc      :   Security test: /dev/kvm exists as root:kvm with mode 660 or 666, and the kvm module stack is loadable
# @TC        :   TC-SEC-CV-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_container_virt_08_kvm_device"
KVM_DEV_PATH="${KVM_DEV_PATH:-/dev/kvm}"
KVM_SYS_CLASS_PATH="${KVM_SYS_CLASS_PATH:-/sys/class/misc/kvm}"
KVM_MODULE_PATH="${KVM_MODULE_PATH:-/sys/module/kvm}"
KVM_RULE_DIRS="${KVM_RULE_DIRS:-/usr/lib/udev/rules.d/ /usr/lib/tmpfiles.d/}"

# 判据（三段，全部可判定）：
#   1 设备存在：/dev/kvm 与 /sys/class/misc/kvm 都存在；任一不存在判红，消息写实测；
#   2 属主属组：user 必须是 root；getent group kvm 有输出时 group 必须是 kvm；
#   3 权限：mode ∈ {660, 666} 判绿（660 RHEL 系 / 666 Debian 系同代口径）；
#     其它任何值（777、664、600、640 …）判红，消息同时写实测 mode 与两端口径。
# kvm 模块栈另作前置：/sys/module/kvm 不存在时先 modprobe kvm，仍不存在判红。
# udev/tmpfiles 规则只作证据（evidence: kvm-rule-source / kvm-rule-owner），不参与判定；
#   grep 无命中 rc≠0 是正常结果，读不到规则目录写 UNAVAILABLE。
# 下面的 KVM_* 路径只在离线自证时覆盖成桩路径，运行期默认即真实路径。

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

# 只读证据：设备节点原文 + udev/tmpfiles 规则命中 + 命中文件的 rpm 归属。
# 不改变判定，也不因 grep 无命中/目录不可读而 exit。
function cv08_kvm_evidence() {
    local dev=$1
    shift
    local node rules grep_rc first_hit rule_file rule_owner owner_rc
    node=$(timeout 10 ls -l "${dev}" 2>&1 | tr '\n' '|')
    LOG_INFO "evidence: kvm-node=${node}"
    rules=$(timeout 20 grep -rn kvm "$@" 2>/dev/null)
    grep_rc=$?
    if [ -z "${rules}" ]; then
        case "${grep_rc}" in
            1) LOG_INFO "evidence: kvm-rule-source=无" ;;
            *) LOG_INFO "evidence: kvm-rule-source=UNAVAILABLE" ;;
        esac
        return 0
    fi
    first_hit=$(printf '%s\n' "${rules}" | head -n 1)
    LOG_INFO "evidence: kvm-rule-source=${first_hit}"
    printf '%s\n' "${rules}" | cut -d: -f1 | LC_ALL=C sort -u | while read -r rule_file; do
        [ -n "${rule_file}" ] || continue
        rule_owner=$(timeout 20 rpm -qf "${rule_file}" 2>/dev/null)
        owner_rc=$?
        if [ "${owner_rc}" -ne 0 ] || [ -z "${rule_owner}" ]; then
            rule_owner="not-owned"
        fi
        LOG_INFO "evidence: kvm-rule-owner=${rule_file}=${rule_owner}"
    done
}

function run_test() {
    LOG_INFO "Start to run test."

    mod_state=$(timeout 10 lsmod 2>/dev/null | awk '$1 ~ /^kvm/ { print $1 }' | tr '\n' ',')
    LOG_INFO "lsmod 中的 kvm 模块: '${mod_state:-<none>}'; $(dirname "${KVM_MODULE_PATH}"): $([ -d "${KVM_MODULE_PATH}" ] && echo present || echo absent)"

    mod_ok=0
    if [ -d "${KVM_MODULE_PATH}" ]; then
        mod_ok=1
    else
        timeout 60 modprobe kvm >"${TEST_DIR}/modprobe.out" 2>&1
        modprobe_rc=$?
        modprobe_out=$(tr '\n' '|' <"${TEST_DIR}/modprobe.out" | head -c 400)
        LOG_WARN "kvm 模块未加载, 执行 modprobe kvm: rc=${modprobe_rc} 输出='${modprobe_out}'"
        if [ -d "${KVM_MODULE_PATH}" ]; then
            mod_ok=1
        else
            LOG_ERROR "kvm 模块不可用: modprobe kvm 后 ${KVM_MODULE_PATH} 仍不存在; lsmod: $(timeout 10 lsmod 2>/dev/null | grep -E '^kvm' | tr '\n' '|'); modinfo kvm: $(timeout 30 modinfo kvm 2>&1 | tr '\n' '|' | head -c 600); dnf list --available kernel-modules: $(timeout 60 dnf list --available kernel-modules 2>&1 | tail -n 3 | tr '\n' '|')"
        fi
    fi

    cv08_kvm_evidence "${KVM_DEV_PATH}" ${KVM_RULE_DIRS}

    dev_present=0
    dev_attrs=""
    dev_mode=""
    dev_user=""
    dev_group=""
    stat_rc=0
    if [ -e "${KVM_DEV_PATH}" ]; then
        dev_present=1
        dev_mode=$(timeout 10 stat -c '%a' "${KVM_DEV_PATH}" 2>"${TEST_DIR}/stat.err")
        stat_rc=$?
        dev_user=$(timeout 10 stat -c '%U' "${KVM_DEV_PATH}" 2>/dev/null)
        dev_group=$(timeout 10 stat -c '%G' "${KVM_DEV_PATH}" 2>/dev/null)
        dev_attrs="${dev_mode} ${dev_user}:${dev_group}"
    fi
    misc_state=$([ -e "${KVM_SYS_CLASS_PATH}" ] && echo present || echo absent)
    kvm_group=$(getent group kvm 2>/dev/null | head -n 1)
    LOG_INFO "/dev/kvm present=${dev_present} attrs='${dev_attrs}'; ${KVM_SYS_CLASS_PATH}=${misc_state}; getent group kvm='${kvm_group}'"

    result=0
    if [ "${dev_present}" -eq 0 ] || [ "${misc_state}" != "present" ]; then
        LOG_ERROR "前置缺失: /dev/kvm present=${dev_present} /sys/class/misc/kvm=${misc_state} (期望两者都存在, 不允许当设备不存在即通过); ls -l /dev/kvm: $(timeout 10 ls -l "${KVM_DEV_PATH}" 2>&1 | tr '\n' '|'); /sys/class/misc/kvm: $(timeout 10 ls -ld "${KVM_SYS_CLASS_PATH}" 2>&1 | tr '\n' '|')"
        result=1
    elif [ "${stat_rc}" -ne 0 ] || [ -z "${dev_mode}" ]; then
        LOG_ERROR "取值失败: stat -c '%a' ${KVM_DEV_PATH} rc=${stat_rc} (期望 0 且 mode 非空); stderr: $(tr '\n' '|' <"${TEST_DIR}/stat.err" | head -c 300)"
        result=1
    else
        if [ "${dev_user}" != "root" ]; then
            LOG_ERROR "属主不符: 实测 ${dev_user}:${dev_group} (期望 user=root); /dev/kvm: $(timeout 10 ls -l "${KVM_DEV_PATH}" 2>&1 | tr '\n' '|')"
            result=1
        fi
        if [ -n "${kvm_group}" ] && [ "${dev_group}" != "kvm" ]; then
            LOG_ERROR "属组不符: 实测 ${dev_user}:${dev_group} (getent group kvm 有输出, 期望 group=kvm); /dev/kvm: $(timeout 10 ls -l "${KVM_DEV_PATH}" 2>&1 | tr '\n' '|')"
            result=1
        fi
        case "${dev_mode}" in
            660 | 666) ;;
            *)
                LOG_ERROR "mode=${dev_mode} 不在同代口径 {660(RHEL系),666(Debian系)} 之内 (期望 660 或 666); user:group=${dev_user}:${dev_group}"
                result=1
                ;;
        esac
    fi

    if [ "${mod_ok}" -ne 1 ]; then
        LOG_ERROR "kvm 模块栈不可用: ${KVM_MODULE_PATH} 不存在 (expect 存在或 modprobe 后可加载)"
        result=1
    fi
    CHECK_RESULT "${result}" 0 0 "object=/dev/kvm 与 kvm 模块 expected 设备与 /sys/class/misc 存在, user=root, group∈{kvm}, mode∈{660,666} actual module_ok=${mod_ok} dev_present=${dev_present} misc=${misc_state} attrs='${dev_attrs}' group_declared='${kvm_group}' lsmod='${mod_state:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 只卸掉本用例自己加载的模块：原本就在（或内建）时不动它。
    if [ -d "${KVM_MODULE_PATH}" ] && [ -z "${mod_state}" ]; then
        LOG_INFO "kvm 模块由本用例 modprobe 加载, 但虚拟机监控程序正在使用时不卸载; 保留加载状态 (不做 rmmod, 避免影响并发用例)"
    fi
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
