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

# Wall-clock budget, in seconds. Three dnf network steps are each bounded at 600s
# (check-update in pre_test, check-update and update in run_test: 3 x 600 = 1800),
# which equals the framework's 30m default exactly - one slow mirror then leaves no
# room for the retention assertions and the case is killed mid-update. 2400 keeps
# the same per-step bound and adds 600s for startup, the rpm/loader/ESP checks and
# the post_test removal.
EXECUTE_T=2400
# Must stay equal to the framework timeout above: change both together.
budget_s=2400

# The installed kernel package set, as NEVRAs. The pre-test baseline names exactly
# what post_test has to remove, so the running kernel can be excluded from it.
function kernel_pkg_set() {
    rpm -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n' |
        grep -E '^linux(-core|-modules|-modules-extra|-dtbs|-headers)?-[0-9]' | sort
}

# Drops the NEVRAs that belong to one kernel version ($1). A NEVRA is spelled
# NAME-VERSION-RELEASE.ARCH, and uname -r carries VERSION-RELEASE.ARCH, so the
# version appears either at the end or followed by the arch suffix; a plain suffix
# grep both misses the arch form and hits a longer version that starts the same way.
function without_running_kernel() {
    local rv="-$1"
    awk -v rv="${rv}" '
        substr($0, length($0) - length(rv) + 1) == rv {next}
        index($0, rv ".") > 0 {next}
        {print}
    '
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    # `rpm -q ... | sort >file` reports sort's status, so an unreadable rpm database
    # looked like an empty inventory and fell into the "need multiple kernels" skip.
    rpm -q --qf '%{version}-%{release}\n' linux >"${TEST_DIR}/versions-before.raw" 2>"${TEST_DIR}/versions-before.err"
    rpm_rc=$?
    sort -V <"${TEST_DIR}/versions-before.raw" >"${TEST_DIR}/versions-before.log"
    kernel_count=$(grep -c . "${TEST_DIR}/versions-before.log")
    test "${rpm_rc}" -eq 0 && test "${kernel_count}" -gt 0
    CHECK_RESULT $? 0 0 "cannot read the installed kernel versions from rpm: rpm_rc=${rpm_rc} count=${kernel_count} versions=[$(tr '\n' ' ' <"${TEST_DIR}/versions-before.log")] stderr=[$(tail -n 5 "${TEST_DIR}/versions-before.err" | tr '\n' '|')]"
    kernel_pkg_set >"${TEST_DIR}/kernel-before-pkgs.log"
    current=$(uname -r)
    oldest=$(head -n 1 "${TEST_DIR}/versions-before.log")
    # A single kernel is a missing precondition for retention pruning. Whether the repository
    # could supply a second one is read here, not assumed in the message: a hard-coded version
    # in that sentence would keep claiming "exactly one package" after the repository changed.
    if [ "${kernel_count}" -lt 2 ]; then
        timeout 300 dnf -q repoquery --available --latest-limit 1 --qf '%{version}-%{release}' \
            linux >"${TEST_DIR}/repo-kernels.log" 2>"${TEST_DIR}/repo-kernels.err"
        repo_kernel_rc=$?
        LOG_WARN "skip: need multiple kernels with the running one being the oldest (count=${kernel_count} current=${current} oldest=${oldest}); repository-side available kernel versions (repoquery rc=${repo_kernel_rc})=[$(tr '\n' ' ' <"${TEST_DIR}/repo-kernels.log")] err=[$(tail -n 3 "${TEST_DIR}/repo-kernels.err" | tr '\n' '|')]"
        exit 255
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
    elif [ "${check_rc}" -eq 0 ]; then
        LOG_WARN "skip[no-update]: no kernel update is available to trigger retention pruning (rc=${check_rc})"
        exit 255
    elif [ "${check_rc}" -ne 100 ]; then
        # 1 is "I could not answer", anything else is a dnf/repo error. The old code
        # skipped on every non-100 rc, which reported a broken repository as "the
        # environment has nothing to prune".
        LOG_ERROR "dnf --refresh check-update linux could not query the repositories: rc=${check_rc} (neither 0=no update nor 100=update available): $(tail -n 10 "${TEST_DIR}/check-update.log" | tr '\n' '|')"
        exit 1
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

    # Expected result 4b: the running kernel survived the pruning, and every version
    # the update removed is a non-running one. The old assertion built `pruned` from a
    # set difference and only grepped it: an empty difference (nothing pruned) made
    # the check true by construction, so a retention rule that removed the running
    # kernel's files while keeping its rpm entry was invisible. Two facts now:
    #   1. rpm still has the running kernel (retention kept it),
    #   2. when the dnf transcript shows removals, none of them names the running
    #      version.
    pruned=$(comm -23 "${TEST_DIR}/versions-before.log" "${TEST_DIR}/versions-after.log")
    rpm -q --qf '%{version}-%{release}\n' linux | grep -qxF "${version}"
    running_retained_rc=$?
    removed_lines=$(grep -E '^[[:space:]]*(Erasing|Erase|Removing|Remove|Removed)[[:space:]]*:?[[:space:]]*linux(-core|-modules|-modules-extra|-dtbs|-headers)?-[0-9]' "${TEST_DIR}/update.log")
    removed_running=0
    if [ -n "${removed_lines}" ] && printf '%s\n' "${removed_lines}" | grep -qF -- "-${version}"; then
        removed_running=1
    fi
    test "${running_retained_rc}" -eq 0 && test "${removed_running}" -eq 0
    CHECK_RESULT $? 0 0 "the running kernel ${version} was pruned or dropped from rpm: retained_rc=${running_retained_rc} removed_running=${removed_running} pruned=[$(printf '%s ' ${pruned})] removed_lines=[$(printf '%s' "${removed_lines}" | tr '\n' '|')] update_tail=[$(tail -n 10 "${TEST_DIR}/update.log" | tr '\n' '|')]"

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
    # The entry whose payload paths result 7 resolves; empty when the assertion above
    # already failed, which result 7 then reports as unresolved instead of guessing.
    entry_conf="${entries[0]:-}"

    # Expected result 7: ESP linux and initrd are present and non-empty.
    # The payload paths come from the loader entry, not from /boot/efi/<version>/:
    # this image's entry carries `linux /openruyi/<version>/linux`, and the flat
    # per-version directory it used to point at does not exist, so the hard-coded
    # path failed a correctly installed kernel.
    linux_rel=$(awk '$1 == "linux" {print $2; exit}' "${entry_conf}" 2>/dev/null)
    initrd_rel=$(awk '$1 == "initrd" {print $2; exit}' "${entry_conf}" 2>/dev/null)
    esp_linux=""
    esp_initrd=""
    [ -n "${linux_rel}" ] && esp_linux="/boot/efi${linux_rel}"
    [ -n "${initrd_rel}" ] && esp_initrd="/boot/efi${initrd_rel}"
    test -n "${esp_linux}" && test -s "${esp_linux}" &&
        test -n "${esp_initrd}" && test -s "${esp_initrd}"
    CHECK_RESULT $? 0 0 "ESP image or initrd for ${version} is missing/empty: entry='${entry_conf:-<none>}' linux='${esp_linux:-<unresolved>}' initrd='${esp_initrd:-<unresolved>}' ls_linux=[$(ls -l "${esp_linux}" 2>&1)] ls_initrd=[$(ls -l "${esp_initrd}" 2>&1)]"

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
    # The kernel this case installed is removed by rpm set difference and the running
    # kernel is excluded by version: retention pruning is what the case tested, not a
    # reason to leave a second kernel installed for the next case.
    restore_failed=0
    before_pkgs=$(cat "${TEST_DIR}/kernel-before-pkgs.log" 2>/dev/null)
    running_kernel=$(uname -r)
    if [ -n "${before_pkgs}" ]; then
        extra_pkgs=$(kernel_pkg_set | grep -vxF "${before_pkgs}" | without_running_kernel "${running_kernel}")
        attempt=0
        while [ -n "${extra_pkgs}" ] && [ "${attempt}" -lt 3 ]; do
            attempt=$((attempt + 1))
            dnf -y remove ${extra_pkgs} >"${TEST_DIR}/remove-new-kernels-${attempt}.log" 2>&1
            remove_rc=$?
            LOG_INFO "removal attempt ${attempt}: rc=${remove_rc}, packages=$(printf '%s ' ${extra_pkgs})"
            if [ "${remove_rc}" -ne 0 ]; then
                LOG_WARN "dnf remove failed on attempt ${attempt}: $(tail -n 5 "${TEST_DIR}/remove-new-kernels-${attempt}.log")"
            fi
            extra_pkgs=$(kernel_pkg_set | grep -vxF "${before_pkgs}" | without_running_kernel "${running_kernel}")
        done
        now_pkgs=$(kernel_pkg_set | without_running_kernel "${running_kernel}")
        before_without_running=$(printf '%s\n' "${before_pkgs}" | without_running_kernel "${running_kernel}")
        if [ -n "${extra_pkgs}" ] || [ "${now_pkgs}" != "${before_without_running}" ]; then
            restore_failed=1
            CHECK_RESULT "${now_pkgs}" "${before_without_running}" 1 "the kernel packages installed by this case were not removed after ${attempt} attempt(s): extra=[$(printf '%s ' ${extra_pkgs})] now=[$(printf '%s ' ${now_pkgs})] before=[$(printf '%s ' ${before_pkgs})] running=${running_kernel}"
        fi
    fi
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
    if [ "${restore_failed}" -ne 0 ]; then
        # post_test runs from the framework's EXIT trap after the case's status was
        # decided; exiting 1 here is what makes a failed restore count as a failure.
        exit 1
    fi
}

main "$@"
