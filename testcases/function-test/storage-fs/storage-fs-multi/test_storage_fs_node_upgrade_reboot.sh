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
# below. The wait for node2 to answer ssh again is bounded at 900s by wait_node_return.
# 8 + 1800 + 900 = 2708s, and 3000s leaves ~290s for the boot-id and kernel checks, so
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

# rpm -q linux prints linux-<version>-<release>; uname -r prints <version>-<release>.
# The kernel ships as Name: linux with no kernel or linux-core package.
function newest_kernel() {
    printf '%s\n' "$1" | sed 's/^linux-//' | sort -V | tail -n 1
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
    kern_owner=$(node_cmd "rpm -qf --qf '%{NAME}-%{VERSION}-%{RELEASE}\n' /usr/lib/modules/\$(uname -r)" 2>&1)
    LOG_INFO "kernel package: rpm -q linux='${kern_pkg}' whatprovides-modules='${kern_owner}' uname_r=$(node_cmd 'uname -r')"
    printf '%s' "${kern_pkg}" | grep -qE '^linux-[0-9]'
    CHECK_RESULT $? 0 0 "no linux kernel package on node2: rpm -q linux='${kern_pkg}' owner='${kern_owner}'"

    kernel_pkgs_before=$(node_cmd "rpm -q linux | sort -V")
    running_before=$(node_cmd "uname -r")
    kernel_newest_before=$(newest_kernel "${kernel_pkgs_before}")
    boot_id_before=$(node_boot_id)
    test -n "${running_before}" && test -n "${boot_id_before}" && printf '%s' "${kernel_newest_before}" | grep -qE '^[0-9]'
    CHECK_RESULT $? 0 0 "node2 returned no usable kernel package/boot id before the upgrade: rpm_kernel='${kernel_pkgs_before}' uname_r='${running_before}' boot_id='${boot_id_before}'"

    LOG_INFO "node2 before upgrade: kernel packages [$(printf '%s' "${kernel_pkgs_before}" | tr '\n' ' ')] running '${running_before}'"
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

    kernel_pkgs_after=$(node_cmd "rpm -q linux | sort -V")
    kernel_newest_after=$(newest_kernel "${kernel_pkgs_after}")
    LOG_INFO "node2 after upgrade: kernel packages [$(printf '%s' "${kernel_pkgs_after}" | tr '\n' ' ')]"
    if [ "${kernel_newest_after}" != "${kernel_newest_before}" ]; then
        kernel_upgraded=1
        LOG_INFO "node2 kernel package changed by the upgrade: ${kernel_newest_before} -> ${kernel_newest_after}"
    else
        kernel_upgraded=0
        if grep -qiE 'Nothing to do|already.*up to date' "${TEST_DIR}/dnf-upgrade.log"; then
            LOG_INFO "node2 is already up to date: dnf upgrade reported no work to do, kernel stays ${kernel_newest_before}"
        else
            LOG_INFO "node2 upgraded other packages but the kernel package did not change, kernel stays ${kernel_newest_before}"
        fi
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
    kernel_pkgs_final=$(node_cmd "rpm -q linux | sort -V")
    kernel_newest_final=$(newest_kernel "${kernel_pkgs_final}")
    LOG_INFO "node2 after reboot: running '${running_after}', boot_id '${boot_id_before}' -> '${boot_id_after}', kernel packages [$(printf '%s' "${kernel_pkgs_final}" | tr '\n' ' ')]"
    test "${running_after}" = "${kernel_newest_final}"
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
