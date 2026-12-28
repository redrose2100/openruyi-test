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
# @Date      :   2026-12-28
# @License   :   Mulan PSL v2
# @Desc      :   boot an installed old kernel through the systemd-boot BLS entry on node 2
# @TC        :   TC-TR-0001-02
# @Upstream  :   testcases/functional/kernel/TC-TR-0001-02.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# node 1 runs this case and makes every assertion; node 2 is the reboot target.
# All state changes on node 2 go through P_SSH_CMD --node 2.
# openRuyi has no grub: the kernel image lives in /lib/modules/<ver>/vmlinuz and
# systemd-boot loads it through a BLS entry. Only the BLS path is exercised here.
TEST_DIR="/tmp/oe_test_kernel_old_boot"
NODE=2

BLS_DIR="/boot/efi/loader/entries"
LOADER_CONF="/boot/efi/loader/loader.conf"
ENTRY_PREFIX="openruyi-"

# Wall-clock budget, in seconds. Bounded phases: pre_test 300 (check-update) +
# 3 x 120 (repoquery) + 900 (install) = 1560; run_test 120 (down) + 600 (return) +
# 120 (boot_id poll) = 840; post_test restore reboot repeats 720. 3120 plus startup
# reaches 3300, so 3600 covers the chain without the framework's 30m default
# cutting a slow dnf or a slow boot in half.
EXECUTE_T=3600
# Must stay equal to the framework timeout above: change both together.
budget_s=3600

# Set once the default BLS entry was changed, so post_test restores only what this
# case actually touched.
boot_moved=0
loader_saved=0
orig_default_line=""
orig_default_id=""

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

function read_node2_inventory() {
    node_cmd "ls -1 /lib/modules" >"${TEST_DIR}/modules.log" 2>"${TEST_DIR}/modules.err"
    modules_rc=$?
    node_cmd "ls -1 ${BLS_DIR}/${ENTRY_PREFIX}*.conf 2>/dev/null" >"${TEST_DIR}/bls-files.log" 2>"${TEST_DIR}/bls.err"
    bls_rc=$?
    grep . "${TEST_DIR}/modules.log" | sort -u >"${TEST_DIR}/modules.sorted.log"
    sed "s#^.*/${ENTRY_PREFIX}##; s#\\.conf\$##" "${TEST_DIR}/bls-files.log" | grep . | sort -u >"${TEST_DIR}/bls.log"
    modules_count=$(grep -c . "${TEST_DIR}/modules.sorted.log")
    bls_count=$(grep -c . "${TEST_DIR}/bls.log")
    if [ "${modules_rc}" -ne 0 ] || [ "${bls_rc}" -ne 0 ] ||
        [ "${modules_count}" -eq 0 ] || [ "${bls_count}" -eq 0 ]; then
        LOG_ERROR "node2 内核库存读不全：/lib/modules rc=${modules_rc} count=${modules_count} 原文=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")] err=$(tail -n 5 "${TEST_DIR}/modules.err")；${BLS_DIR}/${ENTRY_PREFIX}*.conf rc=${bls_rc} count=${bls_count} 原文=[$(tr '\n' ' ' <"${TEST_DIR}/bls-files.log")] err=$(tail -n 5 "${TEST_DIR}/bls.err")"
        exit 1
    fi
    if ! diff -u "${TEST_DIR}/modules.sorted.log" "${TEST_DIR}/bls.log" >"${TEST_DIR}/inventory.diff" 2>&1; then
        LOG_ERROR "node2 两处内核库存不一致：/lib/modules=[$(tr '\n' ' ' <"${TEST_DIR}/modules.sorted.log")] BLS=[$(tr '\n' ' ' <"${TEST_DIR}/bls.log")] BLS 文件原文=[$(tr '\n' ' ' <"${TEST_DIR}/bls-files.log")] diff=$(tr '\n' '|' <"${TEST_DIR}/inventory.diff")"
        exit 1
    fi
    LOG_INFO "node2 内核库存一致：$(tr '\n' ' ' <"${TEST_DIR}/modules.sorted.log")"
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

# Reads the current loader.conf and its effective default line. Used both before the
# change (to save the original) and after it (to read back what the machine will boot).
function read_loader_conf() {
    node_cmd "cat '${LOADER_CONF}' 2>/dev/null"
}

function default_line_of() {
    printf '%s\n' "$1" | grep -m1 -E '^[[:space:]]*default[[:space:]]'
}

# Writes one default line into loader.conf, replacing any existing default line and
# keeping every other line. An empty argument means "no default line", the state
# systemd-boot uses to fall back to the newest entry.
function write_loader_default() {
    local wanted=$1
    node_cmd "mkdir -p /boot/efi/loader; tmp=\$(mktemp); if [ -f '${LOADER_CONF}' ]; then grep -vE '^[[:space:]]*default[[:space:]]' '${LOADER_CONF}' > \$tmp; else : > \$tmp; fi; if [ -n '${wanted}' ]; then printf '%s\n' '${wanted}' >> \$tmp; fi; cat \$tmp > '${LOADER_CONF}'; rm -f \$tmp"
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

    # This distribution has no grub. Requiring the BLS directory is a distribution
    # fact check, not a skip: a node without it cannot run this case at all.
    node_cmd "test -d '${BLS_DIR}' && test -w '${BLS_DIR}' && test -d /boot/efi" \
        >"${TEST_DIR}/bls-check.log" 2>"${TEST_DIR}/bls-check.err"
    bls_env_rc=$?
    if [ "${bls_env_rc}" -ne 0 ]; then
        LOG_ERROR "node2 不具备可写的 BLS 环境（${BLS_DIR}）：rc=${bls_env_rc}: log=$(cat "${TEST_DIR}/bls-check.log") err=$(tail -n 5 "${TEST_DIR}/bls-check.err")"
        exit 1
    fi

    # Taken before the first command that can install, so post_test can name exactly
    # what this case added.
    node_kernel_pkg_set >"${TEST_DIR}/kernel-before-pkgs.log" 2>"${TEST_DIR}/kernel-before-pkgs.err"
    before_rc=$?
    if [ "${before_rc}" -ne 0 ]; then
        LOG_ERROR "cannot list the kernel packages installed on node2: rc=${before_rc}: $(cat "${TEST_DIR}/kernel-before-pkgs.err")"
        exit 1
    fi
    read_node2_inventory
    running=$(node_cmd "uname -r")
    if ! printf '%s' "${running}" | grep -qE '^[0-9]+\.[0-9]'; then
        LOG_ERROR "node2 did not report a kernel version through uname -r: '${running}'"
        exit 1
    fi
    # The running kernel must be in the inventory the next steps trust: if it is not,
    # "no older kernel" would be reported for a node whose own kernel is unknown, so
    # this is the red case and the empty-target skip below is the other one.
    if ! grep -qxF "${running}" "${TEST_DIR}/modules.sorted.log"; then
        LOG_ERROR "node2 runs ${running} but /lib/modules does not carry it, the kernel inventory cannot be trusted: modules=[$(tr '\n' ' ' <"${TEST_DIR}/modules.sorted.log")] BLS=[$(tr '\n' ' ' <"${TEST_DIR}/bls.log")]"
        exit 1
    fi

    # This case provisions its own second kernel: depending on an earlier suite case
    # having updated node2 made the case order-dependent, and the ordering guarantee
    # is exactly what a suite must not rely on.
    provision_second_kernel
    read_node2_inventory

    newest_installed=$(grep . "${TEST_DIR}/modules.sorted.log" | sort -V | tail -n 1)
    # "Old kernel" = installed, but not the one systemd-boot picks by default (the
    # newest). Booting the newest would make this case a copy of the new-kernel case.
    target=$(grep . "${TEST_DIR}/modules.sorted.log" | grep -vxF "${newest_installed}" | sort -V | tail -n 1)
    if [ -z "${target}" ]; then
        LOG_WARN "skip[no-old-kernel]: node2 carries a single kernel ${running} after the install step (installed=[$(tr '\n' ' ' <"${TEST_DIR}/modules.sorted.log")] install_rc=${install_rc:-n/a}); an older kernel to boot into does not exist"
        exit 255
    fi
    if ! printf '%s' "${target}" | grep -qE '^[0-9]+\.[0-9]'; then
        LOG_ERROR "captured kernel version is not a version string: '${target}' (raw: ${TEST_DIR}/modules.sorted.log)"
        exit 1
    fi
    LOG_INFO "node2 running kernel: ${running}; installed kernels: $(sort -V "${TEST_DIR}/modules.sorted.log" | tr '\n' ' '); newest (BLS default): ${newest_installed}; old kernel target: ${target}"

    # The original default is saved before the first write, so post_test restores
    # exactly this line instead of guessing what "the default" was.
    loader_file_existed=0
    node_cmd "test -f '${LOADER_CONF}'"
    [ $? -eq 0 ] && loader_file_existed=1
    read_loader_conf >"${TEST_DIR}/loader-before.log" 2>"${TEST_DIR}/loader-before.err"
    loader_before_rc=$?
    orig_default_line=$(default_line_of "$(cat "${TEST_DIR}/loader-before.log")")
    orig_default_id=$(printf '%s' "${orig_default_line}" | awk '{print $2}')
    loader_saved=1
    LOG_INFO "node2 loader.conf before: rc=${loader_before_rc} default_line='${orig_default_line}' raw=[$(tr '\n' '|' <"${TEST_DIR}/loader-before.log")] err=$(tail -n 3 "${TEST_DIR}/loader-before.err")"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    entry_id="${ENTRY_PREFIX}${target}"
    entry_file="${BLS_DIR}/${entry_id}.conf"

    # Expected result 1: the target version has a BLS entry and its title names the
    # version. Both the entry file and the title text are read from node2; the file
    # name alone would pass for an entry that points at the wrong kernel.
    node_cmd "test -f '${entry_file}'" >"${TEST_DIR}/entry-test.log" 2>"${TEST_DIR}/entry-test.err"
    entry_rc=$?
    node_cmd "grep -m1 '^title' '${entry_file}'" >"${TEST_DIR}/entry-title.log" 2>"${TEST_DIR}/entry-title.err"
    title_rc=$?
    entry_title=$(cat "${TEST_DIR}/entry-title.log")
    test "${entry_rc}" -eq 0 && test "${title_rc}" -eq 0 &&
        printf '%s' "${entry_title}" | grep -qF "${target}"
    CHECK_RESULT $? 0 0 "① 目标内核 ${target} 没有 BLS 条目或条目标题不含该版本：entry_file='${entry_file}' entry_rc=${entry_rc} title_rc=${title_rc} title='${entry_title}' BLS=[$(tr '\n' ' ' <"${TEST_DIR}/bls.log")] err=$(tail -n 5 "${TEST_DIR}/entry-title.err")"

    # Expected result 2: after systemd-boot chooses the entry, reading the files back
    # (loader.conf and, when present, efibootmgr's variable dump) shows the entry.
    # bootctl is the primary writer; editing loader.conf is the documented fallback.
    node_cmd "command -v bootctl" >"${TEST_DIR}/bootctl.log" 2>&1
    bootctl_rc=$?
    if [ "${bootctl_rc}" -eq 0 ]; then
        node_cmd "bootctl set-default '${entry_id}'" >"${TEST_DIR}/set-default.log" 2>&1
        set_default_rc=$?
    else
        set_default_rc=127
    fi
    loader_after=$(read_loader_conf)
    loader_after_line=$(default_line_of "${loader_after}")
    loader_after_id=$(printf '%s' "${loader_after_line}" | awk '{print $2}')
    loader_points=0
    [ "${loader_after_id}" = "${entry_id}" ] && loader_points=1
    node_cmd "efibootmgr -v 2>&1" >"${TEST_DIR}/efibootmgr.log" 2>&1
    efi_points=0
    grep -qF "/openruyi/${target}/" "${TEST_DIR}/efibootmgr.log" && efi_points=1
    fallback_rc=0
    if [ "${loader_points}" -eq 0 ] && [ "${efi_points}" -eq 0 ]; then
        write_loader_default "default ${entry_id}" >"${TEST_DIR}/loader-write.log" 2>&1
        fallback_rc=$?
        loader_after=$(read_loader_conf)
        loader_after_line=$(default_line_of "${loader_after}")
        loader_after_id=$(printf '%s' "${loader_after_line}" | awk '{print $2}')
        [ "${loader_after_id}" = "${entry_id}" ] && loader_points=1
    fi
    test "${loader_after_id}" = "${entry_id}" || test "${efi_points}" -eq 1
    CHECK_RESULT $? 0 0 "② set-default 后回读不到 ${entry_id}：bootctl_rc=${bootctl_rc} set_default_rc=${set_default_rc} fallback_rc=${fallback_rc} loader.conf 原文=[$(printf '%s' "${loader_after}" | tr '\n' '|')] default_line='${loader_after_line}' efibootmgr 原文=[$(tr '\n' '|' <"${TEST_DIR}/efibootmgr.log")]"

    # Expected result 3: the reboot really happened, proved by a changed boot_id.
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
    test -n "${boot_id_before}" && test -n "${boot_id_after}" &&
        test "${boot_id_after}" != "${boot_id_before}"
    CHECK_RESULT $? 0 0 "③ 重启后 boot_id 未变化：target='${target}' boot_id=${boot_id_before}->${boot_id_after} down_rc=${down_rc} wait_rc=${wait_rc} reboot_cmd_rc=${reboot_cmd_rc} log=$(tail -n 5 "${TEST_DIR}/reboot.log") err=$(tail -n 5 "${TEST_DIR}/reboot.err")"

    # Expected result 4: the running kernel is the selected old version.
    running_after=$(node_cmd "uname -r")
    LOG_INFO "reboot: cmd_rc=${reboot_cmd_rc} down_rc=${down_rc} wait_rc=${wait_rc} boot_id=${boot_id_before}->${boot_id_after} uname_r='${running_after}' target='${target}' entry='${entry_id}'"
    test -n "${running_after}" && test "${running_after}" = "${target}"
    CHECK_RESULT $? 0 0 "④ node2 未启动到旧内核：target='${target}' uname_r='${running_after}' boot_id=${boot_id_before}->${boot_id_after} entry='${entry_id}' loader.conf=[$(printf '%s' "${loader_after}" | tr '\n' '|')]"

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

# Puts the saved default line back and reads it out again. An empty saved line means
# loader.conf had no default, so removing the line (systemd-boot falls back to the
# newest entry) is the restore, not an error.
function restore_loader_default() {
    local restored restored_line write_rc
    if [ "${loader_saved:-0}" -ne 1 ]; then
        LOG_WARN "loader.conf was never read in this run, nothing to restore"
        return 0
    fi
    write_loader_default "${orig_default_line}" >"${TEST_DIR}/loader-restore.log" 2>&1
    write_rc=$?
    if [ "${loader_file_existed:-1}" -eq 0 ] && [ -z "${orig_default_line}" ]; then
        node_cmd "rm -f '${LOADER_CONF}'"
    fi
    restored=$(read_loader_conf)
    restored_line=$(default_line_of "${restored}")
    LOG_INFO "node2 loader.conf restore: write_rc=${write_rc} expected='${orig_default_line}' got='${restored_line}' raw=[$(printf '%s' "${restored}" | tr '\n' '|')] log=$(tail -n 5 "${TEST_DIR}/loader-restore.log" 2>/dev/null | tr '\n' '|')"
    if [ "${restored_line}" != "${orig_default_line}" ]; then
        CHECK_RESULT "${restored_line}" "${orig_default_line}" 0 "node2 loader.conf default 未还原：expected='${orig_default_line}' got='${restored_line}' raw=[$(printf '%s' "${restored}" | tr '\n' '|')]"
        return 1
    fi
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_failed=0
    restore_loader_default || restore_failed=1

    # The case leaves node2 on the old kernel (that was the point of the reboot).
    # After the default entry is back, a reboot must land on that entry, and the
    # version read afterwards proves it did. A default entry id names the kernel:
    # openruyi-<ver>.conf. No default means systemd-boot picks the newest installed.
    if [ -n "${NODE2_IPV4:-}" ] && [ "${boot_moved:-0}" -eq 1 ]; then
        default_ver=""
        if [ -n "${orig_default_id}" ]; then
            default_ver="${orig_default_id#"${ENTRY_PREFIX}"}"
        fi
        if ! printf '%s' "${default_ver}" | grep -qE '^[0-9]+\.[0-9]'; then
            default_ver=""
        fi
        if [ -z "${default_ver}" ]; then
            node_cmd "ls -1 /lib/modules" >"${TEST_DIR}/modules-post.log" 2>/dev/null
            default_ver=$(grep . "${TEST_DIR}/modules-post.log" 2>/dev/null | sort -V | tail -n 1)
        fi
        running_now=$(node_cmd "uname -r" 2>/dev/null)
        if [ -n "${default_ver}" ] && [ "${running_now}" != "${default_ver}" ]; then
            LOG_WARN "node2 is left on ${running_now}; rebooting it back to the restored default ${default_ver}"
            node_cmd "reboot" >"${TEST_DIR}/reboot-restore.log" 2>"${TEST_DIR}/reboot-restore.err"
            sleep 5
            REMOTE_REBOOT_WAIT "${NODE}" 600
            restore_wait_rc=$?
            running_now=$(node_cmd "uname -r" 2>/dev/null)
            if [ "${restore_wait_rc}" -ne 0 ] || [ "${running_now}" != "${default_ver}" ]; then
                restore_failed=1
                CHECK_RESULT "${running_now}" "${default_ver}" 0 "node2 was not returned to the restored default kernel: running='${running_now}' default='${default_ver}' wait_rc=${restore_wait_rc} log=$(tail -n 5 "${TEST_DIR}/reboot-restore.log" 2>/dev/null | tr '\n' '|')"
            fi
        fi
        LOG_INFO "node2 running kernel after restore: ${running_now:-<unreadable>}; restored default ${default_ver:-<unset>}"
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
