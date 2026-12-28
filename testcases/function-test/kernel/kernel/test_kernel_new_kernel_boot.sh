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

# Wall-clock budget, in seconds. Every phase is bounded on its own: pre_test
# 600 (check-update) + 3 x 120 (repoquery) + 900 (install), run_test 120 (node down)
# + 600 (REMOTE_REBOOT_WAIT) + 120 (boot_id poll), post_test 3 x 300 (removal) plus a
# 720 (restore reboot) only when the case's kernel is the running one. The worst
# chain is ~4200s, above the framework's 30m default, so the budget is declared.
EXECUTE_T=4200
# Must stay equal to the framework timeout above: change both together.
budget_s=4200

function node_cmd() {
    P_SSH_CMD --node "${NODE}" --cmd "$1"
}

# The kernel package set on node2, as NEVRAs. pre_test records it and post_test
# removes the set difference, so every package this case installed is removed by
# what the rpm database says appeared, not by parsing a dnf transcript.
function node_kernel_pkg_set() {
    node_cmd "rpm -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n' | grep -E '^linux(-core|-modules|-modules-extra|-dtbs|-headers)?-[0-9]' | sort"
}

# Kernel images are NOT always /boot/vmlinuz-<ver>. openRuyi keeps the image inside the
# module tree (/usr/lib/modules/<ver>/vmlinuz) and has no /boot/vmlinuz-* at all, so a
# probe that only reads /boot reports "0 bootable kernels" on a machine that has two.
# Both layouts are listed, versions only, one per line, sorted and de-duplicated.
function node_bootable_kernel_versions() {
    node_cmd "ls -1 /boot/vmlinuz-* 2>/dev/null | sed 's#^/boot/vmlinuz-##'; ls -1 /usr/lib/modules/*/vmlinuz /lib/modules/*/vmlinuz 2>/dev/null | sed -E 's#^/usr/lib/modules/([^/]+)/vmlinuz\$#\1#; s#^/lib/modules/([^/]+)/vmlinuz\$#\1#'" |
        grep . | sort -u
}

# Drops the NEVRAs that belong to one kernel version (its argument). A NEVRA is
# spelled NAME-VERSION-RELEASE.ARCH and uname -r carries VERSION-RELEASE.ARCH, so the
# version is either the suffix or is followed by the arch suffix.
function without_running_kernel() {
    local rv="-$1"
    awk -v rv="${rv}" '
        substr($0, length($0) - length(rv) + 1) == rv {next}
        index($0, rv ".") > 0 {next}
        {print}
    '
}

# Last 20 lines of a node2 dnf transcript, one LOG_INFO per line, so a skip can be
# told apart from a repo problem in the suite log without guessing.
function log_dnf_tail() {
    local _label=$1 _file=$2 _line
    LOG_INFO "node2 ${_label} output, last 20 lines:"
    if [ -s "${_file}" ]; then
        while IFS= read -r _line; do
            LOG_INFO "  ${_line}"
        done < <(tail -n 20 "${_file}")
    else
        LOG_INFO "  <empty: ${_file}>"
    fi
}

# Enabled repositories on node2. Zero means dnf has nowhere to fetch a kernel
# from (repo-missing), which must not be reported as "the repo has only one
# kernel". The count tolerates both the table form (header + one row per repo)
# and the -q id-per-line form; the explicit "No repositories ..." line wins.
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


    node_cmd "test -f /boot/grub/grub.cfg && command -v grub-reboot >/dev/null && command -v grub-editenv >/dev/null" \
        >"${TEST_DIR}/grub-check.log" 2>&1
    grub_env_rc=$?
    if [ "${grub_env_rc}" -ne 0 ]; then
        LOG_ERROR "node2 不具备 grub-reboot/grub-editenv 或 /boot/grub/grub.cfg：rc=${grub_env_rc}: $(cat "${TEST_DIR}/grub-check.log")"
        exit 255
    fi

    # The kernel set before any change: post_test removes the rpm set difference,
    # so it has to be taken before the first dnf command that can install.
    node_kernel_pkg_set >"${TEST_DIR}/kernel-before-pkgs.log" 2>"${TEST_DIR}/kernel-before-pkgs.err"
    before_rc=$?
    if [ "${before_rc}" -ne 0 ]; then
        LOG_ERROR "cannot list the kernel packages installed on node2: rc=${before_rc}: $(cat "${TEST_DIR}/kernel-before-pkgs.err")"
        exit 1
    fi
    node_cmd "ls -1 /usr/lib/modules" >"${TEST_DIR}/modules-before.log" 2>"${TEST_DIR}/modules-before.err"
    modules_before_rc=$?
    node_bootable_kernel_versions >"${TEST_DIR}/vmlinuz-before.log" 2>"${TEST_DIR}/vmlinuz-before.err"
    vmlinuz_before_rc=$?
    if [ "${modules_before_rc}" -ne 0 ] || [ "${vmlinuz_before_rc}" -ne 0 ]; then
        LOG_ERROR "cannot list the kernels installed on node2: modules_rc=${modules_before_rc} vmlinuz_rc=${vmlinuz_before_rc}；modules_err=[$(cat "${TEST_DIR}/modules-before.err")] vmlinuz_err=[$(cat "${TEST_DIR}/vmlinuz-before.err")]"
        exit 1
    fi

    repo_count=$(node_repo_count)
    repolist_rc=$?
    LOG_INFO "node2 enabled repositories: ${repo_count} (repolist rc=${repolist_rc}): $(tr '\n' ' ' <"${TEST_DIR}/repolist.log")"
    if [ "${repolist_rc}" -ne 0 ]; then
        log_dnf_tail "repolist" "${TEST_DIR}/repolist.log"
        LOG_WARN "skip[repo-error]: dnf repolist --enabled failed on node2 (rc=${repolist_rc}), so the repository state cannot be read: $(tr '\n' '|' <"${TEST_DIR}/repolist.log")"
        exit 255
    fi
    if [ "${repo_count}" -eq 0 ]; then
        log_dnf_tail "repolist" "${TEST_DIR}/repolist.log"
        LOG_WARN "skip[repo-missing]: node2 has no enabled dnf repository (repolist rc=${repolist_rc}, count=${repo_count}), so no kernel can be fetched: $(tr '\n' '|' <"${TEST_DIR}/repolist.log")"
        exit 255
    fi

    # A mandatory kernel version comes from the repositories, never from an
    # "Installing ..." line: an earlier case in the suite may already have updated
    # node2, in which case update prints nothing and still leaves the new kernel
    # installed and unbooted. check-update classifies the repository; repoquery
    # names the version to install explicitly.
    node_cmd "timeout 600 dnf -q --refresh check-update linux" >"${TEST_DIR}/check-update.log" 2>&1
    check_rc=$?
    LOG_INFO "node2 check-update linux: rc=${check_rc}"
    # Three states, three verdicts: 100 = an update exists, 0 = none (handled below
    # together with the query, because an already installed but unbooted kernel still
    # makes this case runnable), anything else = the repository could not be asked.
    # The old code read an "Installing ..." line out of the transcript instead, so a
    # failed query and "nothing to do" looked the same.
    if [ "${check_rc}" -ne 0 ] && [ "${check_rc}" -ne 100 ]; then
        log_dnf_tail "check-update" "${TEST_DIR}/check-update.log"
        LOG_ERROR "node2 dnf check-update linux failed (rc=${check_rc}, neither 0=no update nor 100=update available): check-update=[$(tr '\n' '|' <"${TEST_DIR}/check-update.log")]"
        exit 1
    fi

    : >"${TEST_DIR}/query.log"
    for _pkg in linux-core linux-modules linux; do
        node_cmd "timeout 120 dnf -q repoquery --available --latest-limit 1 --qf '%{version}-%{release}' ${_pkg}" \
            >"${TEST_DIR}/query-${_pkg}.log" 2>&1
        _query_rc=$?
        printf '%s rc=%s: %s\n' "${_pkg}" "${_query_rc}" "$(tr '\n' ' ' <"${TEST_DIR}/query-${_pkg}.log")" >>"${TEST_DIR}/query.log"
    done
    LOG_INFO "node2 available kernel versions: $(tr '\n' '|' <"${TEST_DIR}/query.log")"

    # The newest version any of the queried kernel package names carries. The
    # explicit newline keeps a transcript without a trailing newline from gluing
    # two versions into one string.
    cand_vr=$(for _pkg in linux-core linux-modules linux; do
        cat "${TEST_DIR}/query-${_pkg}.log" 2>/dev/null
        printf '\n'
    done | grep -E '^[0-9]' | sort -V | tail -n 1)

    running=$(node_cmd "uname -r")
    if ! printf '%s' "${running}" | grep -qE '^[0-9]+\.[0-9]'; then
        LOG_ERROR "cannot read a kernel version from node2 uname -r: '${running}'"
        exit 1
    fi

    if [ -z "${cand_vr}" ]; then
        log_dnf_tail "check-update" "${TEST_DIR}/check-update.log"
        if [ "${check_rc}" -eq 0 ]; then
            LOG_WARN "skip[no-update]: check-update rc=0 and repoquery found no available kernel version, so the repository carries only the installed kernel: query=[$(tr '\n' '|' <"${TEST_DIR}/query.log")]"
            exit 255
        fi
        # rc=100 says an update exists, yet no kernel version can be resolved for it:
        # the repository answered but its kernel packages are unusable.
        LOG_ERROR "node2 check-update linux reported an update (rc=${check_rc}) but repoquery resolved no kernel version: query=[$(tr '\n' '|' <"${TEST_DIR}/query.log")] check-update=[$(tr '\n' '|' <"${TEST_DIR}/check-update.log")]"
        exit 1
    fi

    cand_newer=0
    if [ "${cand_vr}" != "${running}" ] &&
        [ "$(printf '%s\n%s\n' "${cand_vr}" "${running}" | sort -V | tail -n 1)" = "${cand_vr}" ]; then
        cand_newer=1
    fi
    install_attempted=0
    install_rc=0
    if [ "${cand_newer}" -eq 1 ] && ! grep -qxF "${cand_vr}" "${TEST_DIR}/modules-before.log"; then
        install_attempted=1
        # Pin every name the repository actually carries at the queried version.
        # linux-core/linux-modules/linux is the full set; a name the index does not
        # carry at that version is logged instead of being pinned to a spec dnf
        # cannot resolve, so its absence never masquerades as an install failure.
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
            log_dnf_tail "install" "${TEST_DIR}/install.log"
            LOG_WARN "skip[install-failed]: dnf install of kernel ${cand_vr} failed on node2: install_rc=${install_rc} check_rc=${check_rc} query=[$(tr '\n' '|' <"${TEST_DIR}/query.log")] install_tail=[$(tail -n 10 "${TEST_DIR}/install.log" | tr '\n' '|')]"
            exit 255
        fi
    elif [ "${install_attempted}" -eq 0 ]; then
        LOG_INFO "candidate ${cand_vr} needs no install (already installed); check_rc=${check_rc} running=${running}"
    fi

    node_cmd "ls -1 /usr/lib/modules" >"${TEST_DIR}/modules.log" 2>"${TEST_DIR}/modules.err"
    modules_rc=$?
    node_bootable_kernel_versions >"${TEST_DIR}/vmlinuz.log" 2>"${TEST_DIR}/vmlinuz.err"
    vmlinuz_rc=$?
    installed_count=$(grep -c . "${TEST_DIR}/modules.log")
    vmlinuz_count=$(grep -c . "${TEST_DIR}/vmlinuz.log")
    # What the install transaction actually added, from the rpm database. It tells a
    # failed install (nothing was added, environment cannot satisfy the case) apart
    # from an install that "succeeded" and still left no bootable second kernel.
    node_kernel_pkg_set >"${TEST_DIR}/kernel-after-pkgs.log" 2>/dev/null
    install_added=$(awk 'NR == FNR { seen[$0] = 1; next } !($0 in seen)' \
        "${TEST_DIR}/kernel-before-pkgs.log" "${TEST_DIR}/kernel-after-pkgs.log")
    # The boot target must be a different, strictly newer kernel than the running
    # one: that is the whole point of this case. A kernel that is newest overall but
    # is the running one cannot be booted "for the first time".
    target=$(grep . "${TEST_DIR}/modules.log" | grep -vxF "${running}" | sort -V | tail -n 1)
    target_newer=0
    if [ -n "${target}" ] &&
        [ "$(printf '%s\n%s\n' "${running}" "${target}" | sort -V | tail -n 1)" = "${target}" ]; then
        target_newer=1
    fi

    if [ "${modules_rc}" -ne 0 ] || [ "${vmlinuz_rc}" -ne 0 ] ||
        [ "${installed_count}" -lt 2 ] || [ "${vmlinuz_count}" -lt 2 ] ||
        [ "${target_newer}" -ne 1 ] || ! grep -qxF "${target}" "${TEST_DIR}/vmlinuz.log"; then
        if [ "${install_attempted}" -eq 1 ] && [ "${install_rc}" -eq 0 ] && [ -n "${install_added}" ]; then
            # dnf installed kernel packages and node2 still cannot boot one of them:
            # that is the defect this case exists to find, not an environment skip.
            log_dnf_tail "install" "${TEST_DIR}/install.log"
            LOG_ERROR "dnf install of kernel ${cand_vr} succeeded and added [$(printf '%s ' ${install_added})], but node2 has no second bootable kernel: modules_rc=${modules_rc} vmlinuz_rc=${vmlinuz_rc} installed=${installed_count} vmlinuz=${vmlinuz_count} target='${target}' modules=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")] vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")]"
            exit 1
        fi
        if [ "${cand_newer}" -ne 1 ]; then
            skip_label=no-update
        elif [ "${check_rc}" -eq 0 ]; then
            skip_label=no-update
        else
            skip_label=install-failed
        fi
        log_dnf_tail "check-update" "${TEST_DIR}/check-update.log"
        if [ -s "${TEST_DIR}/install.log" ]; then
            log_dnf_tail "install" "${TEST_DIR}/install.log"
        fi
        LOG_WARN "skip[${skip_label}]: node2 has no newer kernel to boot after the install step: running=${running} candidate=${cand_vr} cand_newer=${cand_newer} check_rc=${check_rc} install_rc=${install_rc} install_attempted=${install_attempted} target='${target}' modules=[$(tr '\n' ' ' <"${TEST_DIR}/modules.log")] vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")] modules-before=[$(tr '\n' ' ' <"${TEST_DIR}/modules-before.log")] query=[$(tr '\n' '|' <"${TEST_DIR}/query.log")] install_tail=[$(tail -n 10 "${TEST_DIR}/install.log" 2>/dev/null | tr '\n' '|')]"
        exit 255
    fi
    LOG_INFO "node2 running kernel: ${running}; installed kernels: $(sort -V "${TEST_DIR}/modules.log" | tr '\n' ' '); new kernel target: ${target}"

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
    # target was picked out of modules.log, so comparing it against that same file is
    # true by construction. It is cross-checked against the /boot image grub loads and
    # against the menuentry map read out of grub.cfg instead.
    test -n "${target}" && grep -qxF "${target}" "${TEST_DIR}/vmlinuz.log" &&
        awk -F'\t' -v t="${target}" '$1 == t {found = 1} END {exit !found}' "${TEST_DIR}/menu-map.log"
    CHECK_RESULT $? 0 0 "新内核版本不一致：target='${target}' vmlinuz=[$(tr '\n' ' ' <"${TEST_DIR}/vmlinuz.log")] menu-map=[$(tr '\n' ' ' <"${TEST_DIR}/menu-map.log")]"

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
    # An empty boot_id_before makes "boot_id_after != boot_id_before" true for any
    # later read, so the reboot assertion would be decided by the empty value: red.
    test -n "${boot_id_before}"
    CHECK_RESULT $? 0 0 "cannot read node2 boot_id before the reboot, the 'boot_id changed' comparison would hold for any later value"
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
        test -n "${boot_id_before}" && test -n "${boot_id_after}" &&
        test "${boot_id_after}" != "${boot_id_before}" &&
        test "${running_after}" = "${target}"
    CHECK_RESULT $? 0 0 "node2 未启动到新内核：target='${target}' uname_r='${running_after}' boot_id=${boot_id_before}->${boot_id_after} down_rc=${down_rc} wait_rc=${wait_rc} reboot_cmd_rc=${reboot_cmd_rc} log=$(tail -n 5 "${TEST_DIR}/reboot.log")"

    # Expected result 3 / owner requirement: the one-shot next_entry is consumed by the reboot.
    # A failed grub-editenv read returns nothing, and `! grep next_entry` on empty
    # output is true: the marker line forces the read itself to be checked first.
    editenv_after=$(node_cmd "grub-editenv list; echo __editenv_rc=\$?")
    printf '%s\n' "${editenv_after}" | grep -qx '__editenv_rc=0' &&
        ! printf '%s\n' "${editenv_after}" | grep -q '^next_entry='
    CHECK_RESULT $? 0 0 "无法确认 one-shot next_entry 已被消费：'${editenv_after}'"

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
    # Positive control: an empty lsmod (ssh or /proc unreadable) would make the
    # negative grep below true without proving anything about the module.
    test -n "${lsmod_unloaded}" && ! printf '%s\n' "${lsmod_unloaded}" | grep -q '^dummy'
    CHECK_RESULT $? 0 0 "新内核下 dummy 卸载失败或 lsmod 无输出：rmmod_rc=${rmmod_rc} lsmod=[$(printf '%s' "${lsmod_unloaded}" | head -c 400)] log=$(cat "${TEST_DIR}/rmmod.log")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_failed=0
    restore_node2_boot
    if [ -n "${NODE2_IPV4:-}" ] && [ -s "${TEST_DIR}/kernel-before-pkgs.log" ]; then
        # The removal list is the rpm set difference (before -> now), not the dnf
        # transcript: the explicit install names the version, and a partial or
        # failed install must still be undone. Repeating the difference absorbs a
        # partial or blocked removal.
        before_pkgs=$(cat "${TEST_DIR}/kernel-before-pkgs.log")
        running_now=$(node_cmd "uname -r" 2>/dev/null)
        # The kernel this case installed is the one node2 now boots. Removing it while
        # it runs is not a restore, so the machine is first moved back to the newest
        # kernel it had before the case (a one-shot grub entry, then a reboot).
        case_kernel_running=$(node_kernel_pkg_set 2>/dev/null | grep -vxF "${before_pkgs}" | without_running_kernel "${running_now}" | grep -c .)
        if [ "${case_kernel_running:-0}" -gt 0 ]; then
            prev_kernel=$(grep . "${TEST_DIR}/modules-before.log" 2>/dev/null | sort -V | tail -n 1)
            prev_ref=$(awk -F'\t' -v t="${prev_kernel}" '$1 == t {if ($2 != "") {print $2} else {print $3}; exit}' "${TEST_DIR}/menu-map.log" 2>/dev/null)
            if [ -n "${prev_ref}" ]; then
                LOG_WARN "the kernel this case installed (${running_now}) is the running kernel; rebooting node2 into the pre-case kernel ${prev_kernel} before removing it"
                node_cmd "grub-reboot '${prev_ref}'" >"${TEST_DIR}/grub-reboot-restore.log" 2>&1
                node_cmd "reboot" >"${TEST_DIR}/reboot-restore.log" 2>&1
                sleep 5
                REMOTE_REBOOT_WAIT "${NODE}" 600
                restore_wait_rc=$?
                running_now=$(node_cmd "uname -r" 2>/dev/null)
                if [ "${restore_wait_rc}" -ne 0 ] || [ "${running_now}" != "${prev_kernel}" ]; then
                    restore_failed=1
                    CHECK_RESULT "${running_now}" "${prev_kernel}" 1 "node2 was not returned to the pre-case kernel ${prev_kernel}: running='${running_now}' wait_rc=${restore_wait_rc}"
                fi
            else
                # Recorded rather than guessed: without a menuentry for the pre-case
                # kernel the machine cannot be moved off the case kernel here, and the
                # remove below is limited to kernels that are not running.
                LOG_WARN "no grub menuentry for the pre-case kernel '${prev_kernel}'; the kernel ${running_now} installed by this case stays installed because node2 boots it (restore recorded, removal of a running kernel is never done)"
            fi
        fi
        extra_pkgs=$(node_kernel_pkg_set 2>/dev/null | grep -vxF "${before_pkgs}" | without_running_kernel "${running_now}")
        attempt=0
        while [ -n "${extra_pkgs}" ] && [ "${attempt}" -lt 3 ]; do
            attempt=$((attempt + 1))
            P_SSH_CMD --node 2 --cmd "timeout 300 dnf -y remove ${extra_pkgs}" \
                >"${TEST_DIR}/remove-case-kernels-${attempt}.log" 2>&1
            remove_rc=$?
            LOG_INFO "removal attempt ${attempt}: rc=${remove_rc}, packages=$(printf '%s ' ${extra_pkgs})"
            if [ "${remove_rc}" -ne 0 ]; then
                LOG_WARN "dnf remove failed on attempt ${attempt}: $(tail -n 5 "${TEST_DIR}/remove-case-kernels-${attempt}.log")"
            fi
            extra_pkgs=$(node_kernel_pkg_set 2>/dev/null | grep -vxF "${before_pkgs}" | without_running_kernel "${running_now}")
        done
        now_pkgs=$(node_kernel_pkg_set 2>/dev/null | without_running_kernel "${running_now}")
        before_without_running=$(printf '%s\n' "${before_pkgs}" | without_running_kernel "${running_now}")
        if [ -n "${extra_pkgs}" ] || [ "${now_pkgs}" != "${before_without_running}" ]; then
            restore_failed=1
            CHECK_RESULT "${now_pkgs}" "${before_without_running}" 1 "node2 kernel package set did not return to the pre-case state after ${attempt} removal attempt(s): extra=[$(printf '%s ' ${extra_pkgs})] now=[$(printf '%s ' ${now_pkgs})] before=[$(printf '%s ' ${before_pkgs})] running=${running_now}"
        fi
    fi
    if [ -n "${NODE2_IPV4:-}" ]; then
        LOG_WARN "node2 当前运行内核为 $(node_cmd "uname -r" 2>/dev/null)；next_entry 已清空，node2 下次正常重启会回到 grub 默认项。"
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
