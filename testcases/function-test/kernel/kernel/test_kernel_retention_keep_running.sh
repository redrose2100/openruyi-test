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
# @Desc      :   kernel retention pruning keeps the running oldest kernel
# @TC        :   TC-TR-0001-03
# @Upstream  :   testcases/functional/kernel/TC-TR-0001-03.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_kernel_retention"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rpm -q --qf '%{version}-%{release}\n' linux | sort -V >"${TEST_DIR}/versions-before.log"
    kernel_count=$(grep -c . "${TEST_DIR}/versions-before.log")
    current=$(uname -r)
    oldest=$(head -n 1 "${TEST_DIR}/versions-before.log")
    prefetch_rc=""
    # A single kernel is a missing precondition for retention pruning, but the case can
    # provision the second one itself. Refresh first: a stale mirror repodata hides the
    # kernel the repo already carries, so a plain update would look like "no update".
    if [ "${kernel_count}" -lt 2 ]; then
        timeout 600 dnf --refresh -y update linux >"${TEST_DIR}/prefetch-kernel.log" 2>&1
        prefetch_rc=$?
        case "${prefetch_rc}" in
        0)
            # Re-read the inventory: the attempt may have installed a kernel.
            rpm -q --qf '%{version}-%{release}\n' linux | sort -V >"${TEST_DIR}/versions-before.log"
            kernel_count=$(grep -c . "${TEST_DIR}/versions-before.log")
            oldest=$(head -n 1 "${TEST_DIR}/versions-before.log")
            LOG_INFO "kernel pre-fetch: rc=${prefetch_rc}, installed kernels now [$(tr '\n' ' ' <"${TEST_DIR}/versions-before.log")]"
            ;;
        124)
            LOG_ERROR "pre-fetch kernel refresh timed out after 600s (inner timeout) on the test node, rc=124, no kernel was added: $(tail -n 5 "${TEST_DIR}/prefetch-kernel.log")"
            exit 1
            ;;
        143)
            LOG_ERROR "transport layer killed the kernel refresh, rc=143; cannot tell whether the local dnf is still running or whether the repo has an update: $(tail -n 5 "${TEST_DIR}/prefetch-kernel.log")"
            exit 1
            ;;
        *)
            LOG_ERROR "pre-fetch kernel refresh failed, rc=${prefetch_rc}: $(tail -n 5 "${TEST_DIR}/prefetch-kernel.log")"
            exit 1
            ;;
        esac
        if [ "${kernel_count}" -lt 2 ]; then
            LOG_WARN "skip: need multiple kernels with the running one being the oldest (count=${kernel_count} current=${current} oldest=${oldest}) prefetch=attempted rc=${prefetch_rc} repo=no-update"
            exit 255
        fi
    fi
    if [ "${oldest}" != "${current}" ]; then
        LOG_WARN "skip: need multiple kernels with the running one being the oldest (count=${kernel_count} current=${current} oldest=${oldest})"
        exit 255
    fi
    timeout 600 dnf --refresh check-update linux >"${TEST_DIR}/check-update.log" 2>&1
    check_rc=$?
    if [ "${check_rc}" -eq 124 ]; then
        LOG_ERROR "dnf --refresh check-update linux timed out after 600s (inner timeout), cannot tell whether a kernel update exists: $(tail -n 5 "${TEST_DIR}/check-update.log")"
        exit 1
    elif [ "${check_rc}" -eq 143 ]; then
        LOG_ERROR "transport layer killed dnf --refresh check-update linux, rc=143; cannot tell whether the local dnf is still running or whether a kernel update exists: $(tail -n 5 "${TEST_DIR}/check-update.log")"
        exit 1
    elif [ "${check_rc}" -ne 100 ]; then
        LOG_WARN "skip: no kernel update is available to trigger retention pruning (rc=${check_rc} prefetch_rc=${prefetch_rc:-none})"
        exit 255
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    version=$(uname -r)

    # Expected result 1: an upgradeable kernel is printed and the running kernel is the oldest.
    timeout 600 dnf --refresh check-update linux >"${TEST_DIR}/check-update-run.log" 2>&1
    check_rc=$?
    oldest_now=$(head -n 1 "${TEST_DIR}/versions-before.log")
    test "${check_rc}" -eq 100 && grep -q "linux" "${TEST_DIR}/check-update-run.log" && test "${oldest_now}" = "${version}"
    CHECK_RESULT $? 0 0 "precondition mismatch: rc=${check_rc} oldest='${oldest_now}' running='${version}'"

    # Expected result 2: the full kernel package list is recorded and versions are distinguishable.
    rpm -qa 'linux*' | sort >"${TEST_DIR}/all-packages-before.log"
    test "$(wc -l <"${TEST_DIR}/all-packages-before.log")" -gt 0 &&
        test "$(grep -c . "${TEST_DIR}/versions-before.log")" -ge 2
    CHECK_RESULT $? 0 0 "kernel package/version inventory is incomplete"

    # Expected result 3: the update completes without error.
    timeout 600 dnf --refresh -y update linux >"${TEST_DIR}/update.log" 2>&1
    update_rc=$?
    test "${update_rc}" -eq 0 && ! grep -qiE "^Error|Transaction failed" "${TEST_DIR}/update.log"
    CHECK_RESULT $? 0 0 "kernel update failed, rc=${update_rc}: $(tail -n 10 "${TEST_DIR}/update.log")"

    # Expected result 4: versions after the update.
    rpm -q --qf '%{version}-%{release}\n' linux | sort -V >"${TEST_DIR}/versions-after.log"

    # Expected result 4a: a new kernel version was added.
    newest_added=$(comm -13 "${TEST_DIR}/versions-before.log" "${TEST_DIR}/versions-after.log" | tail -n 1)
    test -n "${newest_added}" && test "$(printf '%s\n%s\n' "${newest_added}" "$(tail -n 1 "${TEST_DIR}/versions-before.log")" | sort -V | tail -n 1)" = "${newest_added}"
    CHECK_RESULT $? 0 0 "no newer kernel was installed: $(diff -u "${TEST_DIR}/versions-before.log" "${TEST_DIR}/versions-after.log")"

    # Expected result 4b: only non-running old kernels were pruned.
    pruned=$(comm -23 "${TEST_DIR}/versions-before.log" "${TEST_DIR}/versions-after.log")
    test -z "$(printf '%s\n' "${pruned}" | grep -x "${version}")"
    CHECK_RESULT $? 0 0 "the running kernel ${version} was pruned: ${pruned}"

    # Expected result 4c: the running oldest kernel is still installed.
    rpm -q --qf '%{version}-%{release}\n' linux | grep -qx "${version}"
    CHECK_RESULT $? 0 0 "running kernel ${version} is no longer installed"

    # Expected result 5: its package list is unchanged.
    rpm -qa | grep linux | grep "${version}" | sort >"${TEST_DIR}/packages-running.log"
    test "$(wc -l <"${TEST_DIR}/packages-running.log")" -gt 0 &&
        test "$(comm -23 "${TEST_DIR}/packages-running.log" "${TEST_DIR}/all-packages-before.log" | wc -l)" -eq 0
    CHECK_RESULT $? 0 0 "package list for running kernel changed: $(cat "${TEST_DIR}/packages-running.log")"

    # Expected result 6: the loader entry for the running version still exists.
    shopt -s nullglob
    entries=(/boot/efi/loader/entries/*"${version}"*.conf)
    test "${#entries[@]}" -ge 1
    CHECK_RESULT $? 0 0 "no /boot/efi/loader/entries/*${version}*.conf found"

    # Expected result 7: ESP linux and initrd are present and non-empty.
    test -s "/boot/efi/${version}/linux" && test -s "/boot/efi/${version}/initrd"
    CHECK_RESULT $? 0 0 "ESP image or initrd for ${version} is missing/empty"

    # Expected result 8: driver modules for the running version exist.
    module_count=$(find "/usr/lib/modules/${version}" -name '*.ko*' 2>/dev/null | wc -l)
    test "${module_count}" -gt 0
    CHECK_RESULT $? 0 0 "no module files under /usr/lib/modules/${version}"

    # Expected result 9: dummy loads and unloads with matching lsmod state.
    modprobe dummy >"${TEST_DIR}/modprobe.log" 2>&1
    load_rc=$?
    lsmod >"${TEST_DIR}/lsmod-loaded.log" 2>&1
    modprobe -r dummy >"${TEST_DIR}/rmmod.log" 2>&1
    unload_rc=$?
    lsmod >"${TEST_DIR}/lsmod-unloaded.log" 2>&1
    test "${load_rc}" -eq 0 && grep -q "^dummy" "${TEST_DIR}/lsmod-loaded.log" &&
        test "${unload_rc}" -eq 0 && ! grep -q "^dummy" "${TEST_DIR}/lsmod-unloaded.log"
    CHECK_RESULT $? 0 0 "dummy module load/unload mismatch: load=${load_rc} unload=${unload_rc}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    modprobe -r dummy >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
