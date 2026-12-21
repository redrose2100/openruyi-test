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

# Measured on 2026-12-18 (task 182): the dnf upgrade on node 2 moved 121 packages
# and took ~12.5 min, the reboot wait allows another 10 min, then the kernel and
# boot-id checks need a couple of minutes. That does not fit mugen's default
# 30 min budget - the run was cut at ~30 min right after REMOTE_REBOOT without a
# CHECK_RESULT line. The budget below is the measured value with ~2x headroom,
# not a relaxed assertion.
EXECUTE_T=3600
# Must stay equal to the framework timeout above: change both together.
budget_s=3600

function node_cmd() {
    P_SSH_CMD --node "${NODE}" --cmd "$1"
}

function node_boot_id() {
    node_cmd "cat /proc/sys/kernel/random/boot_id"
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

# rpm -q linux prints linux-<version>-<release>; uname -r prints <version>-<release>.
# The kernel ships as Name: linux with no kernel or linux-core package.
function newest_kernel() {
    printf '%s\n' "$1" | sed 's/^linux-//' | sort -V | tail -n 1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ -z "${NODE2_IPV4:-}" ]; then
        LOG_ERROR "missing 2-machine environment: NODE2_IPV4 is empty, TC-TR-0009-09 needs node2 as the upgraded and rebooted machine."
        exit 255
    fi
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
    LOG_INFO "node2 dnf upgrade starting: $(date '+%F %T'), budget ${budget_s}s, reboot wait 600s"
    node_cmd "dnf upgrade -y" >"${TEST_DIR}/dnf-upgrade.log" 2>&1
    upgrade_rc=$?
    LOG_INFO "node2 dnf upgrade finished: $(date '+%F %T'), elapsed $(( $(date +%s) - upgrade_start ))s, rc=${upgrade_rc}, tail: $(tail -n 5 "${TEST_DIR}/dnf-upgrade.log" | tr '\n' '|')"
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

    REMOTE_REBOOT "${NODE}" 600
    reboot_rc=$?
    CHECK_RESULT "${reboot_rc}" 0 0 "node2 (${NODE2_IPV4}) failed to come back after the reboot that followed dnf upgrade (rc=${reboot_rc})"

    # REMOTE_REBOOT alone cannot say whether node2 is down or this case ran out of time:
    # its only trace is a pair of connection warnings. Record what the node answers right
    # now and how much of the budget was left, so a cut-budget run is distinguishable from
    # a node that did not boot. Runs only on the failure path and asserts nothing.
    if [ "${reboot_rc}" -ne 0 ]; then
        LOG_INFO "node2 did not come back: $(date '+%F %T')"
        LOG_INFO "ping: $(ping -c 3 -W 2 "${NODE2_IPV4}" 2>&1 | tail -n 3 | tr '\n' '|')"
        LOG_INFO "ssh: $(timeout 20 ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=no "root@${NODE2_IPV4}" uptime 2>&1 | tail -n 5 | tr '\n' '|')"
        LOG_INFO "elapsed since the dnf upgrade started: $(( $(date +%s) - upgrade_start ))s (upgrade_start=${upgrade_start}, reboot wait budget 600s, ${budget_s}s)"
    fi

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
