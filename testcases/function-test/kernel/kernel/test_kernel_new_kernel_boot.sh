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
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   boot the newly installed kernel once through grub-reboot on node 2
# @TC        :   TC-TR-0002-02
# @Upstream  :   testcases/functional/kernel/TC-TR-0002-02.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# node 1 runs this case and makes every assertion; node 2 is the reboot target.
# All state changes on node 2 go through P_SSH_CMD --node 2.
TEST_DIR="/tmp/oe_test_kernel_new_boot"
NODE=2

function node_cmd() {
    P_SSH_CMD --node "${NODE}" --cmd "$1"
}

function wait_node_down() {
    local timeout=${1:-120}
    local waited=0
    while [ "${waited}" -lt "${timeout}" ]; do
        ping -c 1 -w 1 "${NODE2_IPV4}" >/dev/null 2>&1 || return 0
        sleep 1
        waited=$((waited + 1))
    done
    return 1
}

function restore_node2_boot() {
    if [ -z "${NODE2_IPV4:-}" ]; then
        return 0
    fi
    node_cmd "grub-editenv - unset next_entry" >/dev/null 2>&1
    node_cmd "modprobe -r dummy" >/dev/null 2>&1
    return 0
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"

    if [ -z "${NODE2_IPV4:-}" ]; then
        LOG_ERROR "缺少 2 机环境：NODE2_IPV4 为空，TC-TR-0002-02 必须在 machine num=2 的套件里运行（node2 为重启靶机）。"
        exit 255
    fi

    trap restore_node2_boot EXIT

    node_cmd "test -f /boot/grub/grub.cfg && command -v grub-reboot >/dev/null && command -v grub-editenv >/dev/null" \
        >"${TEST_DIR}/grub-check.log" 2>&1
    grub_env_rc=$?
    if [ "${grub_env_rc}" -ne 0 ]; then
        LOG_ERROR "node2 不具备 grub-reboot/grub-editenv 或 /boot/grub/grub.cfg：rc=${grub_env_rc}: $(cat "${TEST_DIR}/grub-check.log")"
        exit 255
    fi

    # This case needs a second kernel on node2 and is the only place in the
    # suite that upgrades it: node1 only issues the command and observes.
    node_cmd "rpm -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n' | grep -E '^linux(-core|-modules|-modules-extra|-dtbs|-headers)?-[0-9]' | sort" \
        >"${TEST_DIR}/kernel-before-pkgs.log" 2>"${TEST_DIR}/kernel-before-pkgs.err"
    before_rc=$?
    if [ "${before_rc}" -ne 0 ]; then
        LOG_ERROR "cannot list the kernel packages installed on node2: rc=${before_rc}: $(cat "${TEST_DIR}/kernel-before-pkgs.err")"
        exit 1
    fi

    P_SSH_CMD --node 2 --cmd "timeout 600 dnf --refresh -y update linux" >"${TEST_DIR}/update.log" 2>&1
    update_rc=$?
    if [ "${update_rc}" -ne 0 ]; then
        LOG_ERROR "dnf update linux failed on node2, rc=${update_rc}: $(tail -n 10 "${TEST_DIR}/update.log")"
        exit 1
    fi
    if ! grep -qE '^[[:space:]]*Installing[[:space:]]*:?[[:space:]]*linux' "${TEST_DIR}/update.log"; then
        LOG_WARN "skip: no kernel update is available on node2, the boot case needs a second kernel"
        exit 255
    fi
    sed -nE 's/^[[:space:]]*Installing[[:space:]]*:?[[:space:]]+([^[:space:]]+).*$/\1/p' "${TEST_DIR}/update.log" |
        grep -E '^linux(-core|-modules|-modules-extra|-dtbs|-headers)?-[0-9]' | sort -u >"${TEST_DIR}/case-installed-pkgs.log"

    node_cmd "ls -1 /usr/lib/modules" >"${TEST_DIR}/modules.log" 2>"${TEST_DIR}/modules.err"
    modules_rc=$?
    node_cmd "ls -1 /boot/vmlinuz-* 2>/dev/null | sed 's#^/boot/vmlinuz-##'" >"${TEST_DIR}/vmlinuz.log" 2>"${TEST_DIR}/vmlinuz.err"
    vmlinuz_rc=$?
    installed_count=$(grep -c . "${TEST_DIR}/modules.log")
    vmlinuz_count=$(grep -c . "${TEST_DIR}/vmlinuz.log")
    if [ "${modules_rc}" -ne 0 ] || [ "${vmlinuz_rc}" -ne 0 ] || [ "${installed_count}" -lt 2 ] || [ "${vmlinuz_count}" -lt 2 ]; then
        LOG_ERROR "node2 未安装两个内核版本：modules_rc=${modules_rc} vmlinuz_rc=${vmlinuz_rc} installed=${installed_count} vmlinuz=${vmlinuz_count}；modules=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")] vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")]"
        exit 255
    fi

    running=$(node_cmd "uname -r")
    target=$(grep . "${TEST_DIR}/modules.log" | sort -V | tail -n 1)
    if ! printf '%s' "${target}" | grep -qE '^[0-9]+\.[0-9]'; then
        LOG_ERROR "captured kernel version is not a version string: '${target}' (raw: ${TEST_DIR}/modules.log)"
        exit 1
    fi
    LOG_INFO "node2 running kernel: ${running}; installed kernels: $(sort -V "${TEST_DIR}/modules.log" | tr '\n' ' '); new kernel target: ${target}"
    if [ "${running}" = "${target}" ]; then
        LOG_WARN "node2 已在运行目标新内核 ${target}，md 前置条件（新内核已装但未重启）未满足，启动验证退化为同版本重启。"
    fi

    node_cmd "grep -nE '^menuentry|vmlinuz-' /boot/grub/grub.cfg" >"${TEST_DIR}/grub-index.log" 2>"${TEST_DIR}/grub-index.err"
    if [ ! -s "${TEST_DIR}/grub-index.log" ]; then
        LOG_ERROR "node2 无法从 /boot/grub/grub.cfg 读出 menuentry 与 vmlinuz 行：$(cat "${TEST_DIR}/grub-index.log")"
    fi
    awk '
        /^[0-9]+:menuentry/ {
            line = $0
            sub(/^[0-9]+:/, "", line)
            id = ""
            if (match(line, /--id[ \t]+[^ \t}]+/)) {
                id = substr(line, RSTART + 5, RLENGTH - 5)
                gsub(/[\047"]/, "", id)
            }
            title = line
            sub(/^menuentry[ \t]*/, "", title)
            sub(/[ \t]*\{.*$/, "", title)
            gsub(/^[\047"]|[\047"]$/, "", title)
            last_id = id
            last_title = title
            next
        }
        /vmlinuz-/ {
            line = $0
            sub(/^[0-9]+:/, "", line)
            if (match(line, /vmlinuz-[^ \t\\]+/)) {
                ver = substr(line, RSTART + 8, RLENGTH - 8)
                if (!(ver in seen)) {
                    seen[ver] = 1
                    printf "%s\t%s\t%s\n", ver, last_id, last_title
                }
            }
        }
    ' "${TEST_DIR}/grub-index.log" >"${TEST_DIR}/menu-map.log"
    while IFS=$'\t' read -r ver entry_id entry_title; do
        LOG_INFO "grub menuentry mapping: kernel=${ver} id='${entry_id}' title='${entry_title}'"
    done <"${TEST_DIR}/menu-map.log"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1 (md step 1): the new kernel version is known and consistent.
    test -n "${target}" && grep -qx "${target}" "${TEST_DIR}/modules.log" &&
        grep -qx "${target}" "${TEST_DIR}/vmlinuz.log"
    CHECK_RESULT $? 0 0 "新内核版本不一致：target='${target}' modules=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")] vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")]"

    # Expected result 2 (md step 2): the new kernel has a grub entry and grub-reboot arms it.
    entry_ref=$(awk -F'\t' -v t="${target}" '$1 == t {if ($2 != "") {print $2} else {print $3}; exit}' "${TEST_DIR}/menu-map.log")
    entry_ok=0
    [ -n "${entry_ref}" ] || entry_ok=1
    if [ -n "${entry_ref}" ]; then
        node_cmd "grub-reboot '${entry_ref}'" >"${TEST_DIR}/grub-reboot.log" 2>&1
        grub_reboot_rc=$?
    else
        LOG_ERROR "node2 的 grub 菜单中没有新内核 ${target} 的 menuentry：$(cat "${TEST_DIR}/grub-index.log")"
        grub_reboot_rc=1
    fi
    editenv_before=$(node_cmd "grub-editenv list" 2>&1)
    printf '%s\n' "${editenv_before}" | grep -q '^next_entry='
    next_entry_set_rc=$?
    test "${entry_ok}" -eq 0 && test "${grub_reboot_rc}" -eq 0 && test "${next_entry_set_rc}" -eq 0
    CHECK_RESULT $? 0 0 "grub-reboot 未生效：entry='${entry_ref}' grub_rc=${grub_reboot_rc} next_entry_rc=${next_entry_set_rc} editenv='${editenv_before}' log=$(tail -n 5 "${TEST_DIR}/grub-reboot.log")"

    # Expected result 3 (md step 3): node2 reboots into the new kernel.
    boot_id_before=$(node_cmd "cat /proc/sys/kernel/random/boot_id")
    node_cmd "reboot" >"${TEST_DIR}/reboot.log" 2>&1
    reboot_cmd_rc=$?
    sleep 5
    wait_node_down 120
    down_rc=$?
    REMOTE_REBOOT_WAIT "${NODE}" 600
    wait_rc=$?
    boot_id_after="${boot_id_before}"
    for _ in $(seq 1 60); do
        boot_id_after=$(node_cmd "cat /proc/sys/kernel/random/boot_id" 2>/dev/null)
        [ -n "${boot_id_after}" ] && [ "${boot_id_after}" != "${boot_id_before}" ] && break
        sleep 2
    done
    running_after=$(node_cmd "uname -r")
    LOG_INFO "reboot: cmd_rc=${reboot_cmd_rc} down_rc=${down_rc} wait_rc=${wait_rc} boot_id=${boot_id_before}->${boot_id_after} uname_r='${running_after}' target='${target}'"
    test "${down_rc}" -eq 0 && test "${wait_rc}" -eq 0 &&
        test -n "${boot_id_after}" && test "${boot_id_after}" != "${boot_id_before}" &&
        test "${running_after}" = "${target}"
    CHECK_RESULT $? 0 0 "node2 未启动到新内核：target='${target}' uname_r='${running_after}' boot_id=${boot_id_before}->${boot_id_after} down_rc=${down_rc} wait_rc=${wait_rc} reboot_cmd_rc=${reboot_cmd_rc} log=$(tail -n 5 "${TEST_DIR}/reboot.log")"

    # Expected result 3 / owner requirement: the one-shot next_entry is consumed by the reboot.
    editenv_after=$(node_cmd "grub-editenv list" 2>&1)
    ! printf '%s\n' "${editenv_after}" | grep -q '^next_entry='
    CHECK_RESULT $? 0 0 "重启后 next_entry 未清空：'${editenv_after}'"

    # Expected result 4 (md step 4): dummy loads and appears in lsmod.
    node_cmd "modprobe dummy" >"${TEST_DIR}/modprobe.log" 2>&1
    modprobe_rc=$?
    lsmod_loaded=$(node_cmd "lsmod")
    printf '%s\n' "${lsmod_loaded}" | grep -q '^dummy'
    CHECK_RESULT $? 0 0 "新内核下 dummy 加载失败：modprobe_rc=${modprobe_rc} log=$(cat "${TEST_DIR}/modprobe.log")"

    # Expected result 4 (md step 4): dummy unloads and disappears from lsmod.
    node_cmd "modprobe -r dummy" >"${TEST_DIR}/rmmod.log" 2>&1
    rmmod_rc=$?
    lsmod_unloaded=$(node_cmd "lsmod")
    ! printf '%s\n' "${lsmod_unloaded}" | grep -q '^dummy'
    CHECK_RESULT $? 0 0 "新内核下 dummy 卸载失败：rmmod_rc=${rmmod_rc} log=$(cat "${TEST_DIR}/rmmod.log")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_node2_boot
    if [ -n "${NODE2_IPV4:-}" ] && [ -s "${TEST_DIR}/case-installed-pkgs.log" ]; then
        before_pkgs=$(cat "${TEST_DIR}/kernel-before-pkgs.log" 2>/dev/null)
        case_pkgs=$(tr '\n' ' ' <"${TEST_DIR}/case-installed-pkgs.log")
        P_SSH_CMD --node 2 --cmd "dnf -y remove ${case_pkgs}" >"${TEST_DIR}/remove-case-kernels.log" 2>&1
        remove_rc=$?
        if [ "${remove_rc}" -ne 0 ]; then
            LOG_ERROR "failed to uninstall the kernel installed by this case: ${case_pkgs} (rc=${remove_rc}, log: ${TEST_DIR}/remove-case-kernels.log)"
        fi
        now_pkgs=$(node_cmd "rpm -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n' | grep -E '^linux(-core|-modules|-modules-extra|-dtbs|-headers)?-[0-9]' | sort" 2>/dev/null)
        if [ "${now_pkgs}" != "${before_pkgs}" ]; then
            LOG_ERROR "node2 kernel package set did not return to the pre-case state: ${now_pkgs} != ${before_pkgs}"
        fi
    fi
    if [ -n "${NODE2_IPV4:-}" ]; then
        LOG_WARN "node2 当前运行内核为 $(node_cmd "uname -r" 2>/dev/null)；next_entry 已清空，node2 下次正常重启会回到 grub 默认项。"
    fi
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
