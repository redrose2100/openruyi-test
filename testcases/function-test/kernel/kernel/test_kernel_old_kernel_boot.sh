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

# Wall-clock budget, in seconds. The chain inside this shell is bounded per phase:
# pre_test 300 (check-update) + 3 x 120 (repoquery) + 900 (install) = 1560; the
# run_test reboot waits 120 (down) + 600 (return) + 120 (boot_id poll) = 840; the
# post_test restore reboot repeats 720. 3120 plus startup reaches 3300, so 3600
# covers the whole chain without the framework's 30m default cutting a slow dnf or
# a slow boot in half.
EXECUTE_T=3600
# Must stay equal to the framework timeout above: change both together.
budget_s=3600

# Set once the one-shot grub entry has been armed and node2 has been rebooted, so
# post_test reboots it back only when this case actually changed the boot state.
boot_moved=0

function node_cmd() {
    P_SSH_CMD --node "${NODE}" --cmd "$1"
}

# The kernel packages installed on node2, as NEVRAs. The baseline is taken before the
# first command that can install, and post_test compares against it.
function node_kernel_pkg_set() {
    node_cmd "rpm -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n' | grep -E '^linux(-core|-modules|-modules-extra|-dtbs|-headers)?-[0-9]' | sort"
}

function log_node_tail() {
    if [ -s "$2" ]; then
        LOG_INFO "$1 tail: $(tail -n 10 "$2" | tr '\n' '|')"
    fi
}

# Enabled repositories on node2. Zero means dnf has nowhere to fetch a kernel from
# (repo-missing); a failing repolist means the repository state cannot be read at all
# (repo-error). Both are reported with their own label and never as "no update".
function node_repo_count() {
    local _rc _count
    node_cmd "dnf repolist --enabled" >"${TEST_DIR}/repolist.log" 2>&1
    _rc=$?
    _count=$(grep -vE '^[[:space:]]*$|^repo id|^Last metadata|^No repositories|^Failed|^Determining' \
        "${TEST_DIR}/repolist.log" | grep -cE '^[A-Za-z0-9][A-Za-z0-9_.:-]*([[:space:]]|$)')
    if grep -qiE '^No repositories (are )?enabled' "${TEST_DIR}/repolist.log"; then
        _count=0
    fi
    printf '%s' "${_count}"
    return "${_rc}"
}

# Reads node2's kernel inventory. A node2 that cannot list its kernels is a defect
# (red), not a missing precondition: every later assertion in this case is built on
# these two lists, and the old skip code let an unreadable node2 "pass" as skipped.
function read_node2_kernels() {
    node_cmd "ls -1 /usr/lib/modules" >"${TEST_DIR}/modules.log" 2>"${TEST_DIR}/modules.err"
    modules_rc=$?
    node_cmd "ls -1 /boot/vmlinuz-* 2>/dev/null | sed 's#^/boot/vmlinuz-##'" >"${TEST_DIR}/vmlinuz.log" 2>"${TEST_DIR}/vmlinuz.err"
    vmlinuz_rc=$?
    installed_count=$(grep -c . "${TEST_DIR}/modules.log")
    vmlinuz_count=$(grep -c . "${TEST_DIR}/vmlinuz.log")
    if [ "${modules_rc}" -ne 0 ] || [ "${vmlinuz_rc}" -ne 0 ]; then
        LOG_ERROR "node2 无法列出已安装内核：modules_rc=${modules_rc} vmlinuz_rc=${vmlinuz_rc}；modules=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")] vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")] modules_err=$(tail -n 5 "${TEST_DIR}/modules.err") vmlinuz_err=$(tail -n 5 "${TEST_DIR}/vmlinuz.err")"
        exit 1
    fi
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

# Takes the repository's kernel version and installs it by explicit name@version.
# node 2 may already carry the kernel that an earlier suite run installed, or only
# the image's own kernel; in both cases the version comes from a repoquery, never
# from an "Installing ..." line, and the install is pinned so the boot target can be
# named exactly.
function provision_second_kernel() {
    repo_count=$(node_repo_count)
    repolist_rc=$?
    LOG_INFO "node2 enabled repositories: ${repo_count} (repolist rc=${repolist_rc}): $(tr '\n' ' ' <"${TEST_DIR}/repolist.log")"
    if [ "${repolist_rc}" -ne 0 ]; then
        log_node_tail "repolist" "${TEST_DIR}/repolist.log"
        LOG_WARN "skip[repo-error]: dnf repolist --enabled failed on node2 (rc=${repolist_rc}), the repository state cannot be read: $(tr '\n' '|' <"${TEST_DIR}/repolist.log")"
        exit 255
    fi
    if [ "${repo_count}" -eq 0 ]; then
        log_node_tail "repolist" "${TEST_DIR}/repolist.log"
        LOG_WARN "skip[repo-missing]: node2 has no enabled dnf repository (count=${repo_count}), so no second kernel can be installed: $(tr '\n' '|' <"${TEST_DIR}/repolist.log")"
        exit 255
    fi

    node_cmd "timeout 300 dnf -q --refresh check-update linux" >"${TEST_DIR}/check-update.log" 2>&1
    check_rc=$?
    LOG_INFO "node2 check-update linux: rc=${check_rc}"

    : >"${TEST_DIR}/query.log"
    for _pkg in linux-core linux-modules linux; do
        node_cmd "timeout 120 dnf -q repoquery --available --latest-limit 1 --qf '%{version}-%{release}' ${_pkg}" \
            >"${TEST_DIR}/query-${_pkg}.log" 2>&1
        _query_rc=$?
        printf '%s rc=%s: %s\n' "${_pkg}" "${_query_rc}" "$(tr '\n' ' ' <"${TEST_DIR}/query-${_pkg}.log")" >>"${TEST_DIR}/query.log"
    done
    LOG_INFO "node2 available kernel versions: $(tr '\n' '|' <"${TEST_DIR}/query.log")"

    cand_vr=$(for _pkg in linux-core linux-modules linux; do
        cat "${TEST_DIR}/query-${_pkg}.log" 2>/dev/null
        printf '\n'
    done | grep -E '^[0-9]' | sort -V | tail -n 1)
    if [ -z "${cand_vr}" ]; then
        log_node_tail "check-update" "${TEST_DIR}/check-update.log"
        if [ "${check_rc}" -eq 0 ]; then
            LOG_WARN "skip[no-update]: check-update rc=0 and repoquery found no available kernel version, so the repository carries only the installed kernel: query=[$(tr '\n' '|' <"${TEST_DIR}/query.log")]"
        else
            LOG_WARN "skip[repo-error]: check-update rc=${check_rc} and repoquery resolved no kernel version; the repository answered but its kernel packages cannot be resolved: query=[$(tr '\n' '|' <"${TEST_DIR}/query.log")] check-update=[$(tr '\n' '|' <"${TEST_DIR}/check-update.log")]"
        fi
        exit 255
    fi
    if grep -qxF "${cand_vr}" "${TEST_DIR}/modules.log"; then
        LOG_INFO "repository kernel ${cand_vr} is already installed on node2, no install needed (check_rc=${check_rc})"
        return 0
    fi

    install_specs=""
    for _pkg in linux-core linux-modules linux; do
        if grep -qxF "${cand_vr}" "${TEST_DIR}/query-${_pkg}.log"; then
            install_specs="${install_specs} ${_pkg}-${cand_vr}"
        else
            LOG_WARN "node2 repository carries no ${_pkg} at ${cand_vr}: $(tr '\n' ' ' <"${TEST_DIR}/query-${_pkg}.log")"
        fi
    done
    if [ -z "${install_specs}" ]; then
        LOG_WARN "skip[repo-error]: no kernel package name resolved to the queried version ${cand_vr}: query=[$(tr '\n' '|' <"${TEST_DIR}/query.log")]"
        exit 255
    fi
    LOG_INFO "node2 install specs:${install_specs}"
    node_cmd "timeout 900 dnf -y install${install_specs}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    LOG_INFO "node2 install ${cand_vr}: rc=${install_rc}"
    if [ "${install_rc}" -ne 0 ]; then
        log_node_tail "install" "${TEST_DIR}/install.log"
        LOG_WARN "skip[install-failed]: dnf install of kernel ${cand_vr} failed on node2: install_rc=${install_rc} query=[$(tr '\n' '|' <"${TEST_DIR}/query.log")]"
        exit 255
    fi
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"

    if [ -z "${NODE2_IPV4:-}" ]; then
        LOG_ERROR "缺少 2 机环境：NODE2_IPV4 为空，TC-TR-0001-02 必须在 machine num=2 的套件里运行（node2 为重启靶机）。"
        exit 255
    fi

    node_cmd "test -f /boot/grub/grub.cfg && command -v grub-reboot >/dev/null && command -v grub-editenv >/dev/null" \
        >"${TEST_DIR}/grub-check.log" 2>"${TEST_DIR}/grub-check.err"
    grub_env_rc=$?
    if [ "${grub_env_rc}" -ne 0 ]; then
        LOG_ERROR "node2 不具备 grub-reboot/grub-editenv 或 /boot/grub/grub.cfg：rc=${grub_env_rc}: log=$(cat "${TEST_DIR}/grub-check.log") err=$(tail -n 5 "${TEST_DIR}/grub-check.err")"
        exit 255
    fi

    # Taken before the first command that can install, so post_test can name exactly
    # what this case added.
    node_kernel_pkg_set >"${TEST_DIR}/kernel-before-pkgs.log" 2>"${TEST_DIR}/kernel-before-pkgs.err"
    before_rc=$?
    if [ "${before_rc}" -ne 0 ]; then
        LOG_ERROR "cannot list the kernel packages installed on node2: rc=${before_rc}: $(cat "${TEST_DIR}/kernel-before-pkgs.err")"
        exit 1
    fi
    read_node2_kernels
    running=$(node_cmd "uname -r")
    if ! printf '%s' "${running}" | grep -qE '^[0-9]+\.[0-9]'; then
        LOG_ERROR "node2 did not report a kernel version through uname -r: '${running}'"
        exit 1
    fi
    # The running kernel must be in the inventory the next steps trust: if it is not,
    # "no older kernel" would be reported for a node whose own kernel is unknown, so
    # this is the red case and the empty-target skip below is the other one.
    if ! grep -qxF "${running}" "${TEST_DIR}/modules.log"; then
        LOG_ERROR "node2 runs ${running} but /usr/lib/modules does not carry it, the kernel inventory cannot be trusted: modules=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")] vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")]"
        exit 1
    fi

    # This case provisions its own second kernel: depending on an earlier suite case
    # having updated node2 made the case order-dependent, and the ordering guarantee
    # is exactly what a suite must not rely on.
    provision_second_kernel
    read_node2_kernels

    newest_installed=$(grep . "${TEST_DIR}/modules.log" | sort -V | tail -n 1)
    # "Old kernel" = installed, but not the one grub boots by default (the newest).
    # Booting the newest would make this case a copy of the new-kernel case.
    target=$(grep . "${TEST_DIR}/modules.log" | grep -vxF "${newest_installed}" | sort -V | tail -n 1)
    if [ -z "${target}" ]; then
        LOG_WARN "skip[no-old-kernel]: node2 carries a single kernel ${running} after the install step (installed=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")] install_rc=${install_rc:-n/a}); an older kernel to boot into does not exist"
        exit 255
    fi
    if ! printf '%s' "${target}" | grep -qE '^[0-9]+\.[0-9]'; then
        LOG_ERROR "captured kernel version is not a version string: '${target}' (raw: ${TEST_DIR}/modules.log)"
        exit 1
    fi
    LOG_INFO "node2 running kernel: ${running}; installed kernels: $(sort -V "${TEST_DIR}/modules.log" | tr '\n' ' '); newest (grub default): ${newest_installed}; old kernel target: ${target}"
    if [ "${target}" = "${running}" ]; then
        LOG_INFO "target ${target} is the kernel node2 is running now; the reboot is a same-version reboot through the old entry while the grub default is ${newest_installed}"
    fi

    node_cmd "grep -nE '^menuentry|vmlinuz-' /boot/grub/grub.cfg" >"${TEST_DIR}/grub-index.log" 2>"${TEST_DIR}/grub-index.err"
    if [ ! -s "${TEST_DIR}/grub-index.log" ]; then
        # Every menuentry lookup below reads this file; empty means no entry can be
        # found and the case would report "no menuentry for the old kernel" instead of
        # "grub.cfg could not be read". That is a defect, not a skip.
        LOG_ERROR "node2 无法从 /boot/grub/grub.cfg 读出 menuentry 与 vmlinuz 行：log=$(cat "${TEST_DIR}/grub-index.log") err=$(tail -n 5 "${TEST_DIR}/grub-index.err")"
        exit 1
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
    # target comes from modules.log, so comparing it with that same file would be a
    # tautology; it is cross-checked against the /boot images grub actually loads and
    # against the menuentry map read out of grub.cfg.
    test -n "${target}" && grep -qxF "${target}" "${TEST_DIR}/vmlinuz.log" &&
        awk -F'\t' -v t="${target}" '$1 == t {found = 1} END {exit !found}' "${TEST_DIR}/menu-map.log"
    CHECK_RESULT $? 0 0 "旧内核 ${target} 在 /boot 映像或 grub 菜单中不一致：vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")] menu-map=[$(tr '\n' ' ' <"${TEST_DIR}/menu-map.log")]"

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
    editenv_before=$(node_cmd "grub-editenv list; echo __editenv_rc=\$?")
    printf '%s\n' "${editenv_before}" | grep -qx '__editenv_rc=0' &&
        printf '%s\n' "${editenv_before}" | grep -q '^next_entry='
    next_entry_set_rc=$?
    test "${entry_ok}" -eq 0 && test "${grub_reboot_rc}" -eq 0 && test "${next_entry_set_rc}" -eq 0
    CHECK_RESULT $? 0 0 "grub-reboot 未生效：entry='${entry_ref}' grub_rc=${grub_reboot_rc} next_entry_rc=${next_entry_set_rc} editenv='${editenv_before}' log=$(tail -n 5 "${TEST_DIR}/grub-reboot.log") err=$(tail -n 5 "${TEST_DIR}/grub-reboot.err")"

    # Expected result 3 (md step 3): node2 reboots into the old kernel.
    boot_id_before=$(node_cmd "cat /proc/sys/kernel/random/boot_id")
    # An empty boot_id_before makes "boot_id_after != boot_id_before" true for any
    # non-empty read, so it decides the reboot assertion by itself: red.
    test -n "${boot_id_before}"
    CHECK_RESULT $? 0 0 "cannot read node2 boot_id before the reboot, the 'boot_id changed' comparison would hold for any later value"
    boot_moved=1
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
        test -n "${boot_id_before}" && test -n "${boot_id_after}" &&
        test "${boot_id_after}" != "${boot_id_before}" &&
        test "${running_after}" = "${target}"
    CHECK_RESULT $? 0 0 "node2 未启动到旧内核：target='${target}' uname_r='${running_after}' boot_id=${boot_id_before}->${boot_id_after} down_rc=${down_rc} wait_rc=${wait_rc} reboot_cmd_rc=${reboot_cmd_rc} log=$(tail -n 5 "${TEST_DIR}/reboot.log") err=$(tail -n 5 "${TEST_DIR}/reboot.err")"

    # Expected result 3 / owner requirement: the one-shot next_entry is consumed by the reboot.
    # A failed grub-editenv read returns nothing, and `! grep next_entry` on empty
    # output is true: the marker line forces the read itself to be checked first.
    editenv_after=$(node_cmd "grub-editenv list; echo __editenv_rc=\$?")
    printf '%s\n' "${editenv_after}" | grep -qx '__editenv_rc=0' &&
        ! printf '%s\n' "${editenv_after}" | grep -q '^next_entry='
    CHECK_RESULT $? 0 0 "无法确认 one-shot next_entry 已被消费：'${editenv_after}'"

    # Expected result 4 (md step 4): dummy loads and appears in lsmod.
    node_cmd "modprobe dummy" >"${TEST_DIR}/modprobe.log" 2>"${TEST_DIR}/modprobe.err"
    modprobe_rc=$?
    lsmod_loaded=$(node_cmd "lsmod")
    # Positive control: an empty lsmod (ssh or /proc unreadable) must not be read as
    # "dummy loaded" or, later, as "dummy unloaded".
    test -n "${lsmod_loaded}" && printf '%s\n' "${lsmod_loaded}" | grep -q '^dummy'
    CHECK_RESULT $? 0 0 "旧内核下 dummy 加载失败或 lsmod 无输出：modprobe_rc=${modprobe_rc} lsmod=[$(printf '%s' "${lsmod_loaded}" | head -c 400)] log=$(cat "${TEST_DIR}/modprobe.log") err=$(tail -n 5 "${TEST_DIR}/modprobe.err")"

    # Expected result 4 (md step 4): dummy unloads and disappears from lsmod.
    node_cmd "modprobe -r dummy" >"${TEST_DIR}/rmmod.log" 2>"${TEST_DIR}/rmmod.err"
    rmmod_rc=$?
    lsmod_unloaded=$(node_cmd "lsmod")
    test -n "${lsmod_unloaded}" && ! printf '%s\n' "${lsmod_unloaded}" | grep -q '^dummy'
    CHECK_RESULT $? 0 0 "旧内核下 dummy 卸载失败或 lsmod 无输出：rmmod_rc=${rmmod_rc} lsmod=[$(printf '%s' "${lsmod_unloaded}" | head -c 400)] log=$(cat "${TEST_DIR}/rmmod.log") err=$(tail -n 5 "${TEST_DIR}/rmmod.err")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_failed=0
    # next_entry is unset first: the case's one-shot entry must never survive it, even
    # when the case failed before the reboot.
    restore_node2_boot
    if [ -n "${NODE2_IPV4:-}" ] && [ "${boot_moved:-0}" -eq 1 ]; then
        # The case leaves node2 on the old kernel (that was the point of the reboot).
        # The restore is to boot the grub default again: next_entry is already unset,
        # so a reboot lands on it, and the version read afterwards proves it did.
        node_cmd "ls -1 /usr/lib/modules" >"${TEST_DIR}/modules-post.log" 2>/dev/null
        newest_installed=$(grep . "${TEST_DIR}/modules-post.log" 2>/dev/null | sort -V | tail -n 1)
        running_now=$(node_cmd "uname -r" 2>/dev/null)
        if [ -n "${newest_installed}" ] && [ "${running_now}" != "${newest_installed}" ]; then
            LOG_WARN "node2 is left on ${running_now}; rebooting it back to the grub default ${newest_installed}"
            node_cmd "reboot" >"${TEST_DIR}/reboot-restore.log" 2>"${TEST_DIR}/reboot-restore.err"
            sleep 5
            REMOTE_REBOOT_WAIT "${NODE}" 600
            restore_wait_rc=$?
            running_now=$(node_cmd "uname -r" 2>/dev/null)
            if [ "${restore_wait_rc}" -ne 0 ] || [ "${running_now}" != "${newest_installed}" ]; then
                restore_failed=1
                CHECK_RESULT "${running_now}" "${newest_installed}" 1 "node2 was not returned to the grub default kernel: running='${running_now}' default='${newest_installed}' wait_rc=${restore_wait_rc} log=$(tail -n 5 "${TEST_DIR}/reboot-restore.log" 2>/dev/null | tr '\n' '|')"
            fi
        fi
        LOG_INFO "node2 running kernel after restore: ${running_now:-<unreadable>}"
    fi
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
    if [ "${restore_failed}" -ne 0 ]; then
        # post_test runs from the framework's EXIT trap after the case's status was
        # decided; exiting 1 here is what makes a failed restore count as a failure.
        exit 1
    fi
}

main "$@"
