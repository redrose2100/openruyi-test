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
# @Desc      :   boot an installed old kernel through grub-reboot on node 2
# @TC        :   TC-TR-0001-02
# @Upstream  :   testcases/functional/kernel/TC-TR-0001-02.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# node 1 runs this case and makes every assertion; node 2 is the reboot target.
# All state changes on node 2 go through P_SSH_CMD --node 2.
TEST_DIR="/tmp/oe_test_kernel_old_boot"
NODE=2

function node_cmd() {
    P_SSH_CMD --node "${NODE}" --cmd "$1"
}

# Reads node2's kernel inventory. A node2 that cannot list its kernels is a missing
# precondition, not a defect, so this keeps the case's skip code.
function read_node2_kernels() {
    node_cmd "ls -1 /usr/lib/modules" >"${TEST_DIR}/modules.log" 2>"${TEST_DIR}/modules.err"
    modules_rc=$?
    node_cmd "ls -1 /boot/vmlinuz-* 2>/dev/null | sed 's#^/boot/vmlinuz-##'" >"${TEST_DIR}/vmlinuz.log" 2>"${TEST_DIR}/vmlinuz.err"
    vmlinuz_rc=$?
    installed_count=$(grep -c . "${TEST_DIR}/modules.log")
    vmlinuz_count=$(grep -c . "${TEST_DIR}/vmlinuz.log")
    if [ "${modules_rc}" -ne 0 ] || [ "${vmlinuz_rc}" -ne 0 ]; then
        LOG_ERROR "node2 无法列出已安装内核：modules_rc=${modules_rc} vmlinuz_rc=${vmlinuz_rc}；modules=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")] vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")] modules_err=$(tail -n 5 "${TEST_DIR}/modules.err") vmlinuz_err=$(tail -n 5 "${TEST_DIR}/vmlinuz.err")"
        exit 255
    fi
}

# One attempt to provision the second kernel this case needs. The refresh is what makes
# the attempt see a kernel a mirror still hides behind stale repodata.
function prefetch_node2_kernel() {
    node_cmd "timeout 600 dnf --refresh -y update linux" >"${TEST_DIR}/prefetch-kernel.log" 2>&1
    prefetch_rc=$?
    case "${prefetch_rc}" in
    0)
        read_node2_kernels
        LOG_INFO "kernel pre-fetch on node2: rc=${prefetch_rc}, installed kernels now [$(tr '\n' ' ' <"${TEST_DIR}/modules.log")]"
        ;;
    124)
        LOG_ERROR "pre-fetch kernel refresh timed out after 600s (inner timeout) on node2, rc=124, no kernel was added: $(tail -n 5 "${TEST_DIR}/prefetch-kernel.log")"
        exit 1
        ;;
    143)
        LOG_ERROR "transport layer killed the kernel refresh on node2, rc=143; cannot tell whether the remote dnf is still running or whether the repo has an update: $(tail -n 5 "${TEST_DIR}/prefetch-kernel.log")"
        exit 1
        ;;
    *)
        LOG_ERROR "pre-fetch kernel refresh failed on node2, rc=${prefetch_rc}: $(tail -n 5 "${TEST_DIR}/prefetch-kernel.log")"
        exit 1
        ;;
    esac
}

function wait_node_down() {
    local timeout=${1:-240}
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
        LOG_ERROR "缺少 2 机环境：NODE2_IPV4 为空，TC-TR-0001-02 必须在 machine num=2 的套件里运行（node2 为重启靶机）。"
        exit 255
    fi

    trap restore_node2_boot EXIT

    node_cmd "test -f /boot/grub/grub.cfg && command -v grub-reboot >/dev/null && command -v grub-editenv >/dev/null" \
        >"${TEST_DIR}/grub-check.log" 2>"${TEST_DIR}/grub-check.err"
    grub_env_rc=$?
    if [ "${grub_env_rc}" -ne 0 ]; then
        LOG_ERROR "node2 不具备 grub-reboot/grub-editenv 或 /boot/grub/grub.cfg：rc=${grub_env_rc}: log=$(cat "${TEST_DIR}/grub-check.log") err=$(tail -n 5 "${TEST_DIR}/grub-check.err")"
        exit 255
    fi

    read_node2_kernels
    # The environment having only one kernel is a missing precondition, not a defect: the
    # two sibling cases of this suite skip on it in the same way. Booting an old kernel
    # needs a second one to boot into, so the case first provisions it itself and only
    # skips when the repo really has nothing newer to install.
    if [ "${installed_count}" -lt 2 ]; then
        prefetch_node2_kernel
        if [ "${installed_count}" -lt 2 ]; then
            LOG_WARN "skip: node2 has ${installed_count} kernel(s) (modules=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")]) and ${vmlinuz_count} image(s) (vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")]); booting an old kernel needs two prefetch=attempted rc=${prefetch_rc} repo=no-update"
            exit 255
        fi
    fi
    # Two installed kernels but fewer than two /boot/vmlinuz-* images means the image
    # ships a kernel without its boot image; expected result 1 depends on that image, so
    # this stays a failure rather than a skip.
    if [ "${vmlinuz_count}" -lt 2 ]; then
        LOG_ERROR "node2 已安装 ${installed_count} 个内核，但 /boot/vmlinuz-* 只有 ${vmlinuz_count} 个：vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")] vmlinuz_err=$(tail -n 5 "${TEST_DIR}/vmlinuz.err")"
        exit 1
    fi

    running=$(node_cmd "uname -r")
    if [ -z "${running}" ]; then
        LOG_ERROR "node2 did not report a running kernel version through uname -r"
        exit 1
    fi
    target=$(grep . "${TEST_DIR}/modules.log" | sort -V | awk -v r="${running}" '
        $0 == r {found = 1; exit}
        {last = $0}
        END {if (found) {print last}}
    ')
    if [ -z "${target}" ]; then
        LOG_WARN "skip: no older kernel is installed on node2, TC-TR-0001-02 needs one to boot into (环境不具备：无更旧内核可引导; running=${running} installed=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")])"
        exit 255
    fi
    if ! printf '%s' "${target}" | grep -qE '^[0-9]+\.[0-9]'; then
        LOG_ERROR "captured kernel version is not a version string: '${target}' (raw: ${TEST_DIR}/modules.log)"
        exit 1
    fi
    LOG_INFO "node2 running kernel: ${running}; installed kernels: $(sort -V "${TEST_DIR}/modules.log" | tr '\n' ' '); old kernel target: ${target}"

    node_cmd "grep -nE '^menuentry|vmlinuz-' /boot/grub/grub.cfg" >"${TEST_DIR}/grub-index.log" 2>"${TEST_DIR}/grub-index.err"
    if [ ! -s "${TEST_DIR}/grub-index.log" ]; then
        LOG_ERROR "node2 无法从 /boot/grub/grub.cfg 读出 menuentry 与 vmlinuz 行：log=$(cat "${TEST_DIR}/grub-index.log") err=$(tail -n 5 "${TEST_DIR}/grub-index.err")"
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

    # Expected result 1 (md step 1): the old kernel version is known and consistent.
    test -n "${target}" && grep -qx "${target}" "${TEST_DIR}/modules.log" &&
        grep -qx "${target}" "${TEST_DIR}/vmlinuz.log"
    CHECK_RESULT $? 0 0 "旧内核版本不一致：target='${target}' modules=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")] vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")]"

    # Expected result 2 (md step 2): the old kernel has a grub entry and grub-reboot arms it.
    entry_ref=$(awk -F'\t' -v t="${target}" '$1 == t {if ($2 != "") {print $2} else {print $3}; exit}' "${TEST_DIR}/menu-map.log")
    entry_ok=0
    [ -n "${entry_ref}" ] || entry_ok=1
    if [ -n "${entry_ref}" ]; then
        node_cmd "grub-reboot '${entry_ref}'" >"${TEST_DIR}/grub-reboot.log" 2>"${TEST_DIR}/grub-reboot.err"
        grub_reboot_rc=$?
    else
        LOG_ERROR "node2 的 grub 菜单中没有旧内核 ${target} 的 menuentry：$(cat "${TEST_DIR}/grub-index.log")"
        grub_reboot_rc=1
    fi
    editenv_before=$(node_cmd "grub-editenv list" 2>&1)
    printf '%s\n' "${editenv_before}" | grep -q '^next_entry='
    next_entry_set_rc=$?
    test "${entry_ok}" -eq 0 && test "${grub_reboot_rc}" -eq 0 && test "${next_entry_set_rc}" -eq 0
    CHECK_RESULT $? 0 0 "grub-reboot 未生效：entry='${entry_ref}' grub_rc=${grub_reboot_rc} next_entry_rc=${next_entry_set_rc} editenv='${editenv_before}' log=$(tail -n 5 "${TEST_DIR}/grub-reboot.log") err=$(tail -n 5 "${TEST_DIR}/grub-reboot.err")"

    # Expected result 3 (md step 3): node2 reboots into the old kernel.
    boot_id_before=$(node_cmd "cat /proc/sys/kernel/random/boot_id")
    node_cmd "reboot" >"${TEST_DIR}/reboot.log" 2>"${TEST_DIR}/reboot.err"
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
    CHECK_RESULT $? 0 0 "node2 未启动到旧内核：target='${target}' uname_r='${running_after}' boot_id=${boot_id_before}->${boot_id_after} down_rc=${down_rc} wait_rc=${wait_rc} reboot_cmd_rc=${reboot_cmd_rc} log=$(tail -n 5 "${TEST_DIR}/reboot.log") err=$(tail -n 5 "${TEST_DIR}/reboot.err")"

    # Expected result 3 / owner requirement: the one-shot next_entry is consumed by the reboot.
    editenv_after=$(node_cmd "grub-editenv list" 2>&1)
    ! printf '%s\n' "${editenv_after}" | grep -q '^next_entry='
    CHECK_RESULT $? 0 0 "重启后 next_entry 未清空：'${editenv_after}'"

    # Expected result 4 (md step 4): dummy loads and appears in lsmod.
    node_cmd "modprobe dummy" >"${TEST_DIR}/modprobe.log" 2>"${TEST_DIR}/modprobe.err"
    modprobe_rc=$?
    lsmod_loaded=$(node_cmd "lsmod")
    printf '%s\n' "${lsmod_loaded}" | grep -q '^dummy'
    CHECK_RESULT $? 0 0 "旧内核下 dummy 加载失败：modprobe_rc=${modprobe_rc} log=$(cat "${TEST_DIR}/modprobe.log") err=$(tail -n 5 "${TEST_DIR}/modprobe.err")"

    # Expected result 4 (md step 4): dummy unloads and disappears from lsmod.
    node_cmd "modprobe -r dummy" >"${TEST_DIR}/rmmod.log" 2>"${TEST_DIR}/rmmod.err"
    rmmod_rc=$?
    lsmod_unloaded=$(node_cmd "lsmod")
    ! printf '%s\n' "${lsmod_unloaded}" | grep -q '^dummy'
    CHECK_RESULT $? 0 0 "旧内核下 dummy 卸载失败：rmmod_rc=${rmmod_rc} log=$(cat "${TEST_DIR}/rmmod.log") err=$(tail -n 5 "${TEST_DIR}/rmmod.err")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_node2_boot
    if [ -n "${NODE2_IPV4:-}" ]; then
        LOG_WARN "node2 当前运行内核为 $(node_cmd "uname -r" 2>/dev/null)；next_entry 已清空，node2 下次正常重启会回到 grub 默认项。"
    fi
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
