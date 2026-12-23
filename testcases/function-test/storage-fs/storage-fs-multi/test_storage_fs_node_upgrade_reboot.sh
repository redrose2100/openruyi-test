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
# @Desc      :   full package upgrade on node 2, reboot and verify the booted kernel
# @TC        :   TC-TR-0009-09
# @Upstream  :   testcases/functional/storage-fs/TC-TR-0009-09.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# node 1 runs this case and makes every assertion; node 2 is the machine that is
# upgraded and rebooted. All state changes on node 2 go through P_SSH_CMD --node 2.
TEST_DIR="/tmp/oe_test_storage_fs_node_upgrade"
NODE=2

# Measured on 2026-12-21 (task 201, suiteId 288628, log
# testTask/201/288628/test_storage_fs_node_upgrade_reboot/2026-12-21_18-11-21.log):
# 8s of startup and pre_test, then a dnf upgrade on node 2 that moved 268 packages and
# took 1063s (18:12:47 -> 18:30:30), then the reboot. That 1063s is one observation, not
# a ceiling - it is the time 268 packages take - so the upgrade itself is bounded at 1800s
# below. The wait for node2 to answer ssh again is bounded at 900s by wait_node_return, and
# the `dnf check-update` probe that decides skip/run is bounded at 90s.
# 8 + 90 + 1800 + 900 + 120 = 2918s, and 3000s leaves ~80s for the remaining checks, so
# every phase inside this shell timeout has a bound of its own.
EXECUTE_T=3000
# Must stay equal to the framework timeout above: change both together.
budget_s=3000

function node_cmd() {
    P_SSH_CMD --node "${NODE}" --cmd "$1"
}

# node_cmd with a bound on the connection attempt. ssh_cmd.py passes paramiko's default
# timeout (none), so probing a node that drops packets blocks the caller for the kernel's
# SYN retry budget on every call. Probes here are bounded so the wait budget below measures
# wall clock instead of connection retries.
function node_cmd_bounded() {
    local conn_timeout=$1
    local cmd=$2
    P_SSH_CMD --node "${NODE}" --timeout "${conn_timeout}" --cmd "${cmd}"
}

function node_boot_id() {
    node_cmd_bounded 20 "cat /proc/sys/kernel/random/boot_id"
}

# Prints the new boot id once node 2 reports one that differs from $1, returns 1 on timeout.
function wait_boot_id_change() {
    local before=$1
    local timeout=${2:-120}
    local waited=0
    local after=""

    while [ "${waited}" -lt "${timeout}" ]; do
        after=$(node_boot_id 2>/dev/null)
        if [ -n "${after}" ] && [ "${after}" != "${before}" ]; then
            printf '%s' "${after}"
            return 0
        fi
        sleep 2
        waited=$((waited + 2))
    done
    return 1
}

# True once ssh on node2 answers again after the reboot. Every probe is bounded
# (ping -W 2, ssh connect 10s), so the 900s budget is wall clock and a hanging connection
# cannot stretch it. Returns 0 on the first answer; otherwise fails the case and names the
# half that is missing: ping=ok ssh=fail is a node that came up with ssh or the boot stuck,
# ping=fail ssh=fail is a node that never came up. Those two need different handling on the
# platform, so the message must not collapse them.
function wait_node_return() {
    local started
    local now
    local elapsed
    local ping_state=fail

    started=$(date +%s)
    while :; do
        now=$(date +%s)
        [ $((now - started)) -lt 900 ] || break
        if node_cmd_bounded 10 "true" >/dev/null 2>&1; then
            LOG_INFO "node2 answered ssh again after $((now - started))s of waiting (reboot issued at ${reboot_issued})"
            return 0
        fi
        if ping -c 1 -W 2 "${NODE2_IPV4}" >/dev/null 2>&1; then
            ping_state=ok
        else
            ping_state=fail
        fi
        sleep 5
    done

    elapsed=$(( $(date +%s) - started ))
    LOG_INFO "node2 wait gave up after ${elapsed}s: reboot issued at ${reboot_issued}, ping_state=${ping_state}, last ping: $(ping -c 3 -W 2 "${NODE2_IPV4}" 2>&1 | tail -n 3 | tr '\n' '|')"
    # 900 is the same literal as the loop bound above: change both together. The text is the
    # anchor for field diagnosis, so it stays literal rather than interpolating the bound.
    LOG_ERROR "node2 did not return within 900s after upgrade: ping=${ping_state} ssh=fail"
    exit 1
}

# Picks the newest build out of `rpm -q --qf '%{VERSION}-%{RELEASE}' linux`, which prints
# one 7.3.6-1.0_575.1.or per installed linux package: exactly what uname -r prints.
# `rpm -q linux` prints linux-7.3.6-1.0_575.1.or.riscv64 instead - the name prefix and the
# architecture suffix make it impossible to equal uname -r, so this case was red on every
# reboot that actually worked (task 201: uname_r=7.3.6-1.0_575.1.or vs 7.3.6-1.0_575.1.or.riscv64).
function newest_kernel() {
    printf '%s\n' "$1" | sort -V | tail -n 1
}

# Both sides of the newest-kernel assertion must name the same build. Kept as a function so
# the self test can drive the real comparison with the strings from the 201 log.
function same_kernel_build() {
    test "$1" = "$2"
}

# Second place where a name built from rpm can diverge from uname -r: the modules directory
# of the running kernel. The three outcomes need different handling and must not collapse
# into one condition:
#   missing  the path does not exist -> our own bug (wrong suffix or wrong release), fail
#   owned    rpm names the owner (linux-core on this image) -> pass, record the package
#   unowned  locally built kernel -> environment, skip this sub-check, never red
# An empty answer from rpm -qf is treated as unowned: rpm named nothing to attribute, which
# is the same "cannot attribute" case and must not turn into a red on the environment.
function check_modules_dir_owner() {
    local release=$1
    local dir_rc

    MODULES_DIR_PATH="/usr/lib/modules/${release}"
    MODULES_DIR_OWNER=""
    node_cmd "test -d '${MODULES_DIR_PATH}'"
    dir_rc=$?
    if [ "${dir_rc}" -ne 0 ]; then
        LOG_ERROR "kernel module dir missing: ${MODULES_DIR_PATH}"
        LOG_INFO "MODULES_DIR state=missing path=${MODULES_DIR_PATH}"
        # The red comes from the probe itself, not from a constant: this is the branch where
        # the path built out of uname -r does not exist, which is this case's own bug.
        CHECK_RESULT "${dir_rc}" 0 0 "kernel module dir missing: ${MODULES_DIR_PATH} (release taken from uname -r, so a suffix in the path is this case's own bug)"
    else
        MODULES_DIR_OWNER=$(node_cmd "rpm -qf --qf '%{NAME}-%{VERSION}-%{RELEASE}' '${MODULES_DIR_PATH}'" 2>&1)
        case "${MODULES_DIR_OWNER}" in
            *"not owned by any package"* | "")
                LOG_WARN "kernel module dir not owned by any package (locally built kernel?)"
                LOG_INFO "MODULES_DIR state=unowned path=${MODULES_DIR_PATH}"
                ;;
            *)
                LOG_INFO "MODULES_DIR state=owned path=${MODULES_DIR_PATH} owner=${MODULES_DIR_OWNER}"
                ;;
        esac
    fi
    # The release goes on a line of its own, after the state line: reading the two out of one
    # aggregated LOG_INFO is how this got misread once already - its value had picked up
    # bash -x trace lines and looked empty. One value per line, in all three states.
    LOG_INFO "MODULES_DIR uname_r=${release}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    # Whether this case may run is decided once, by the MULTINODE guard in the framework
    # (MULTINODE_SKIP); deciding it here as well gives the same rule two homes that drift
    # apart. On an image whose guard is not deployed yet this case simply fails on the
    # missing node2 instead of skipping itself.
    LOG_INFO "node2 is ${NODE2_IPV4}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    node_cmd "true" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "node2 (${NODE2_IPV4}) does not answer ssh before the upgrade starts"

    kern_pkg=$(node_cmd "rpm -q --qf '%{NAME}-%{VERSION}-%{RELEASE}\n' linux" 2>&1)
    running_before=$(node_cmd "uname -r")
    LOG_INFO "kernel package: rpm -q linux='${kern_pkg}' uname_r='${running_before}' modules dir '/usr/lib/modules/${running_before}'"
    printf '%s' "${kern_pkg}" | grep -qE '^linux-[0-9]'
    CHECK_RESULT $? 0 0 "no linux kernel package on node2: rpm -q linux='${kern_pkg}'"

    # The path is built from the uname -r value itself, never from an rpm name that carries
    # the architecture: that suffix is what made the owner lookup unusable before.
    check_modules_dir_owner "${running_before}"

    kernel_pkgs_before=$(node_cmd "rpm -q --qf '%{VERSION}-%{RELEASE}\n' linux | sort -V")
    kernel_newest_before=$(newest_kernel "${kernel_pkgs_before}")
    # The whole installed package set before the upgrade: the "something really moved"
    # judgement after it needs a baseline to diff against.
    pkgset_before=$(node_cmd "rpm -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}\n' | LC_ALL=C sort")
    printf '%s\n' "${pkgset_before}" >"${TEST_DIR}/pkgs-before.txt"
    pkgs_before=$(awk 'NF' "${TEST_DIR}/pkgs-before.txt" | wc -l)
    boot_id_before=$(node_boot_id)
    test -n "${running_before}" && test -n "${boot_id_before}" && printf '%s' "${kernel_newest_before}" | grep -qE '^[0-9]'
    CHECK_RESULT $? 0 0 "node2 returned no usable kernel package/boot id before the upgrade: rpm_kernel='${kernel_pkgs_before}' uname_r='${running_before}' boot_id='${boot_id_before}'"

    LOG_INFO "node2 before upgrade: kernel packages [$(printf '%s' "${kernel_pkgs_before}" | tr '\n' ' ')] running '${running_before}'"
    # "Nothing newer in the repo" is an environment answer, not a defect, and it has to be
    # told apart from "dnf was asked to upgrade and moved nothing" (a real empty run) and
    # from "the repo/metadata could not be read" (a real failure). dnf's own exit codes
    # carry that: 100 = updates available, 0 = none, anything else = error.
    timeout 90 python3 "${OET_PATH}/libs/locallibs/ssh_cmd.py" --node "${NODE}" --cmd "dnf check-update" >"${TEST_DIR}/check-update.log" 2>&1
    check_update_rc=$?
    LOG_INFO "node2 dnf check-update: rc=${check_update_rc}, tail: $(tail -n 5 "${TEST_DIR}/check-update.log" | tr '\n' '|')"
    if [ "${check_update_rc}" -eq 0 ]; then
        LOG_WARN "skip[no-upgrade-candidate] node2 dnf check-update rc=0, the repo has nothing newer, so there is no upgrade to verify: $(tail -n 5 "${TEST_DIR}/check-update.log" | tr '\n' '|')"
        exit 255
    fi
    test "${check_update_rc}" -eq 100
    CHECK_RESULT $? 0 0 "node2 dnf check-update failed with rc=${check_update_rc} (100 = updates available, 0 = none, other = repo-error): $(tail -n 10 "${TEST_DIR}/check-update.log" | tr '\n' '|')"
    upgrade_start=$(date +%s)
    LOG_INFO "node2 dnf upgrade starting: $(date '+%F %T'), budget ${budget_s}s, upgrade limit 1800s, reboot wait 900s"
    LOG_INFO "node2 dnf upgrade anchor start: epoch=$(date +%s) at $(date '+%F %T')"
    # Bounded here instead of left to the shell timeout: 1063s for 268 packages is what the
    # volume costs, not an upper bound, so this phase needs its own ceiling and its own
    # message. P_SSH_CMD is a shell function and timeout can only exec a program, hence the
    # python transport it wraps is called directly. An upgrade cut at 1800s keeps running on
    # node2 after this case exits; the case reports that as its own failure, not as a timeout
    # of the whole run.
    timeout 1800 python3 "${OET_PATH}/libs/locallibs/ssh_cmd.py" --node "${NODE}" --cmd "dnf upgrade -y" >"${TEST_DIR}/dnf-upgrade.log" 2>&1
    upgrade_rc=$?
    LOG_INFO "node2 dnf upgrade finished: $(date '+%F %T'), elapsed $(( $(date +%s) - upgrade_start ))s, rc=${upgrade_rc}, tail: $(tail -n 5 "${TEST_DIR}/dnf-upgrade.log" | tr '\n' '|')"
    LOG_INFO "node2 dnf upgrade anchor end: epoch=$(date +%s) at $(date '+%F %T')"
    # dnf's own summary only exists in the log on node2 (the file is not uploaded), so
    # download time and transaction time cannot be separated from the case log after the
    # run. Print the lines that carry both halves of the cost with the anchored bracket
    # above; the split is still not measured here, but the next round can do it.
    LOG_INFO "node2 dnf upgrade markers: $(grep -nE 'Total download size|Running transaction|Transaction Summary|Complete!' "${TEST_DIR}/dnf-upgrade.log" | tr '\n' '|')"
    if [ "${upgrade_rc}" -eq 124 ]; then
        LOG_ERROR "upgrade exceeded 1800s"
        exit 1
    fi
    CHECK_RESULT "${upgrade_rc}" 0 0 "node2 dnf upgrade failed with rc=${upgrade_rc}: $(tail -n 10 "${TEST_DIR}/dnf-upgrade.log" | tr '\n' '|')"

    kernel_pkgs_after=$(node_cmd "rpm -q --qf '%{VERSION}-%{RELEASE}\n' linux | sort -V")
    kernel_newest_after=$(newest_kernel "${kernel_pkgs_after}")
    LOG_INFO "node2 after upgrade: kernel packages [$(printf '%s' "${kernel_pkgs_after}" | tr '\n' ' ')]"
    # check-update above said rc=100, i.e. the repo does have newer packages, so an
    # unchanged installed NEVRA set here means dnf ran and moved nothing: that is the
    # empty run this case must not pass. Every package dnf moved shows up as a line on
    # one side of the diff; "nothing newer exists" was already handled as a skip.
    pkgset_after=$(node_cmd "rpm -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}\n' | LC_ALL=C sort")
    printf '%s\n' "${pkgset_after}" >"${TEST_DIR}/pkgs-after.txt"
    pkgs_after=$(awk 'NF' "${TEST_DIR}/pkgs-after.txt" | wc -l)
    pkg_delta=$(comm -3 "${TEST_DIR}/pkgs-before.txt" "${TEST_DIR}/pkgs-after.txt" | wc -l)
    LOG_INFO "node2 package set: ${pkgs_before} packages before, ${pkgs_after} after, ${pkg_delta} differing lines"
    test "${pkgs_before}" -gt 0 && test "${pkgs_after}" -gt 0 && test "${pkg_delta}" -gt 0
    CHECK_RESULT $? 0 0 "node2 dnf upgrade returned rc=${upgrade_rc} while dnf check-update had rc=100 (updates available) but no installed package NEVRA changed (before=${pkgs_before} after=${pkgs_after} differing=${pkg_delta}): the upgrade ran and moved nothing"
    if [ "${kernel_newest_after}" != "${kernel_newest_before}" ]; then
        kernel_upgraded=1
        LOG_INFO "node2 kernel package changed by the upgrade: ${kernel_newest_before} -> ${kernel_newest_after}"
    else
        kernel_upgraded=0
        LOG_INFO "node2 other packages changed but the kernel package did not, kernel stays ${kernel_newest_before}"
    fi

    # node2 is rebooted here instead of through REMOTE_REBOOT: remote_reboot.py bounds its
    # wait in iterations, not seconds - 600 rounds of `ping -c 3 -w 3` (>=3s each) and, when
    # ping answers, a paramiko connect with no timeout. A node that does not boot therefore
    # keeps the case inside that loop until the shell timeout kills it (task 201: 40 min in
    # that loop, no CHECK_RESULT line, killed at the shell cap). Whether the reboot command
    # lands is not asserted - ssh regularly drops the connection the reboot it just
    # triggered - what counts is the wait below.
    reboot_issued=$(date '+%F %T')
    node_cmd_bounded 15 "reboot" >/dev/null 2>&1
    reboot_rc=$?
    LOG_INFO "node2 reboot issued at ${reboot_issued}, rc=${reboot_rc}, waiting up to 900s for ssh to answer again"
    wait_node_return

    boot_id_after=$(wait_boot_id_change "${boot_id_before}" 120)
    boot_change_rc=$?
    CHECK_RESULT "${boot_change_rc}" 0 0 "node2 boot id did not change (still '${boot_id_before}'), the reboot command did not take effect"

    running_after=$(node_cmd "uname -r")
    kernel_pkgs_final=$(node_cmd "rpm -q --qf '%{VERSION}-%{RELEASE}\n' linux | sort -V")
    kernel_newest_final=$(newest_kernel "${kernel_pkgs_final}")
    LOG_INFO "node2 after reboot: running '${running_after}', boot_id '${boot_id_before}' -> '${boot_id_after}', kernel packages [$(printf '%s' "${kernel_pkgs_final}" | tr '\n' ' ')]"
    # Both operands must be real strings first: with rpm and uname both answering
    # nothing, same_kernel_build compared "" with "" and passed.
    test -n "${running_after}" && test -n "${kernel_newest_final}" &&
        same_kernel_build "${running_after}" "${kernel_newest_final}"
    CHECK_RESULT $? 0 0 "node2 is not running the newest installed kernel after reboot: uname_r='${running_after}' newest='${kernel_newest_final}'"

    if [ "${kernel_upgraded}" -eq 1 ]; then
        test "${running_after}" != "${running_before}" && test "${kernel_newest_final}" = "${kernel_newest_after}"
        CHECK_RESULT $? 0 0 "kernel packages were upgraded (${kernel_newest_before} -> ${kernel_newest_after}) but node2 still runs '${running_after}'"
    else
        node_cmd "true" >/dev/null 2>&1
        CHECK_RESULT $? 0 0 "node2 did not answer ssh after the reboot in the already-up-to-date branch (uname_r='${running_after}')"
    fi

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
