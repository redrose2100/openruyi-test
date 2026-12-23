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
# @Desc      :   kernel update installs a complete new kernel and boot entry
# @TC        :   TC-TR-0002-01
# @Upstream  :   testcases/functional/kernel/TC-TR-0002-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_kernel_new_entry"

# A BLS loader entry names its payload relative to the ESP root, while the running
# system sees the ESP mounted at /boot/efi. A payload already spelled /boot/...
# is used as is; anything else (empty, relative) resolves to nothing.
function esp_path() {
    case "$1" in
        /boot/*) printf '%s' "$1" ;;
        /*) printf '/boot/efi%s' "$1" ;;
    esac
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    # The rpm database before the transaction: post_test removes the set difference,
    # and the update itself is asserted against this baseline below.
    kernel_pkg_set >"${TEST_DIR}/kernel-before-pkgs.log"
    timeout 600 dnf check-update linux >"${TEST_DIR}/check-update.log" 2>&1
    check_rc=$?
    if [ "${check_rc}" -eq 0 ]; then
        LOG_WARN "skip[no-update]: the configured repositories carry no kernel update (check-update rc=0): $(tail -n 5 "${TEST_DIR}/check-update.log" | tr '\n' '|')"
        exit 255
    fi
    if [ "${check_rc}" -ne 100 ]; then
        # 1 is "I could not answer", anything else is a dnf/repo error: neither says
        # the image is fine, and the old rc!=100 -> 255 turned both into a skip.
        LOG_ERROR "dnf check-update linux could not query the repositories: rc=${check_rc} (neither 0=no update nor 100=update available): $(tr '\n' '|' <"${TEST_DIR}/check-update.log")"
        exit 1
    fi
    # Two different verdicts hide behind one empty df row: an ESP that does not exist
    # or is not mounted is a defect of the machine under test (red), while an ESP
    # with too little free space is a precondition this case cannot satisfy (255).
    if [ ! -d /boot/efi ] || ! df -m /boot/efi >/dev/null 2>&1; then
        LOG_ERROR "the ESP is missing or not mounted: /boot/efi is not a readable mount point (df=$(df -m /boot/efi 2>&1 | tr '\n' '|'))"
        exit 1
    fi
    esp_avail=$(df -m /boot/efi 2>/dev/null | awk 'NR==2 {print $4}')
    if [ -z "${esp_avail}" ]; then
        LOG_ERROR "cannot read the ESP free space: df -m /boot/efi printed no data row: $(df -m /boot/efi 2>&1 | tr '\n' '|')"
        exit 1
    fi
    if [ "${esp_avail}" -lt 100 ]; then
        LOG_WARN "skip[esp-space]: /boot/efi has less than 100 MB free (avail=${esp_avail} MB)"
        exit 255
    fi
    LOG_INFO "End to prepare the test environment."
}

# The installed kernel package set, as NEVRAs. The baseline is taken in pre_test and
# compared after the transaction, so "the update ran" means the rpm database changed.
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

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: the version that will be installed is recorded.
    # repoquery's own rc is captured before the pipe: `repoquery | sort >file` reports
    # sort's status, so a repoquery that failed (no repo, unresolvable query) produced
    # an empty candidate list and only the empty-value check noticed. stderr is kept
    # for the failure message instead of being sent to /dev/null.
    dnf -q repoquery --upgrades linux --qf '%{version}-%{release}\n' >"${TEST_DIR}/candidates.raw" 2>"${TEST_DIR}/candidates.err"
    repoquery_rc=$?
    sort -V -u <"${TEST_DIR}/candidates.raw" >"${TEST_DIR}/candidates.log"
    new_version=$(tail -n 1 "${TEST_DIR}/candidates.log")
    test "${repoquery_rc}" -eq 0 && test -n "${new_version}"
    CHECK_RESULT $? 0 0 "dnf repoquery --upgrades linux failed or returned no version: repoquery_rc=${repoquery_rc} candidates=[$(cat "${TEST_DIR}/candidates.log")] stderr=[$(tail -n 10 "${TEST_DIR}/candidates.err" | tr '\n' '|')]"

    # Expected result 2: the update completes without error.
    dnf -y update linux >"${TEST_DIR}/update.log" 2>&1
    update_rc=$?
    test "${update_rc}" -eq 0 && ! grep -qiE "^Error|Transaction failed" "${TEST_DIR}/update.log"
    CHECK_RESULT $? 0 0 "kernel update failed, rc=${update_rc}: $(tail -n 10 "${TEST_DIR}/update.log")"

    # Expected result 3: the transaction installed a kernel NEVRA that was not there
    # before. rc=0 proves nothing on its own - dnf prints "Nothing to do" and exits 0
    # when the candidate is already installed, and the next assertion ("installed
    # kernel == candidate") then passes without a single package being touched.
    kernel_pkg_set >"${TEST_DIR}/kernel-after-pkgs.log"
    new_pkgs=$(awk 'NR == FNR { seen[$0] = 1; next } !($0 in seen)' \
        "${TEST_DIR}/kernel-before-pkgs.log" "${TEST_DIR}/kernel-after-pkgs.log")
    nothing_to_do=$(grep -i "nothing to do" "${TEST_DIR}/update.log" | tail -n 1)
    test -n "${new_pkgs}"
    CHECK_RESULT $? 0 0 "dnf update returned rc=0 but installed no new kernel NEVRA${nothing_to_do:+; dnf said: ${nothing_to_do}}; before=[$(tr '\n' ' ' <"${TEST_DIR}/kernel-before-pkgs.log")] after=[$(tr '\n' ' ' <"${TEST_DIR}/kernel-after-pkgs.log")] update_tail=[$(tail -n 10 "${TEST_DIR}/update.log" | tr '\n' '|')]"

    # Expected result 4: the newest installed kernel equals the recorded new version.
    installed_version=$(rpm -q --qf '%{version}-%{release}\n' linux | sort -V | tail -n 1)
    test "${installed_version}" = "${new_version}"
    CHECK_RESULT $? 0 0 "installed kernel '${installed_version}' != candidate '${new_version}'"

    # Expected result 5: the kernel body and companion subpackages are installed.
    rpm -q linux >/dev/null 2>&1
    body_rc=$?
    subpkg_count=$(rpm -qa 2>/dev/null | grep -cE "^linux-(core|modules|dtbs)-")
    test "${body_rc}" -eq 0 && test "${subpkg_count}" -gt 0
    CHECK_RESULT $? 0 0 "kernel body or companion subpackages missing: body_rc=${body_rc} subpkgs=${subpkg_count}"

    # Expected result 6: the kernel and its initrd are on the ESP and non-empty.
    # The ESP of this image is not the flat layout /boot/efi/<version>/linux + initrd:
    # the loader entry exists while the version directory does not, so a hard-coded
    # path fails a correctly installed kernel. The loader entry is the authoritative
    # pointer, so the file it boots is resolved (efi= first, then linux=) and asserted.
    # An entry with neither line is a failure, not a pass: the entry proves nothing was
    # installed bootable, and the failure message prints the whole entry.
    boot_entry=$(ls /boot/efi/loader/entries/*"${installed_version}"*.conf 2>/dev/null | head -n 1)
    boot_target=""
    if [ -n "${boot_entry}" ]; then
        boot_target=$(awk '{sub(/^[[:space:]]+/, "")} $1 == "efi" {print $2; exit}' "${boot_entry}")
        if [ -z "${boot_target}" ]; then
            boot_target=$(awk '{sub(/^[[:space:]]+/, "")} $1 == "linux" {print $2; exit}' "${boot_entry}")
        fi
    fi
    boot_image=$(esp_path "${boot_target}")
    boot_initrd=""
    if [ -n "${boot_entry}" ]; then
        boot_initrd=$(awk '{sub(/^[[:space:]]+/, "")} $1 == "initrd" {print $2; exit}' "${boot_entry}")
    fi
    initrd_image=$(esp_path "${boot_initrd}")
    test -n "${boot_entry}" && test -n "${boot_image}" && test -s "${boot_image}"
    esp_rc=$?
    if [ "${esp_rc}" -eq 0 ]; then
        if [ -n "${boot_initrd}" ]; then
            test -s "${initrd_image}"
            esp_rc=$?
        else
            # A unified kernel image (UKI) carries its initrd inside the .efi file, so an
            # entry without an initrd line is legitimate - but "no line" alone is not
            # evidence of anything, and the old code passed on it. The PE section table
            # of a UKI names the embedded payload (.linux, .initrd, .cmdline), so the
            # marker is read out of the image itself. Without it the image carries no
            # evidence of an embedded initrd, which is red, not a pass.
            if LC_ALL=C grep -a -q '\.initrd' "${boot_image}"; then
                LOG_INFO "initrd is embedded in the EFI image: .initrd section marker found in ${boot_image} (no initrd line in the loader entry)"
            else
                LOG_ERROR "no initrd line in '${boot_entry}' and no .initrd section marker in '${boot_image}': the boot image carries no evidence of an embedded initrd"
                esp_rc=1
            fi
        fi
    fi
    CHECK_RESULT "${esp_rc}" 0 0 "bootable payload for ${installed_version} is missing/empty: entry='${boot_entry}' target='${boot_target}' image='${boot_image}' initrd='${boot_initrd}' initrd_image='${initrd_image}' ls_image=[$(ls -l "${boot_image}" 2>&1)] ls_initrd=[$(ls -l "${initrd_image}" 2>&1)] entry_text=[$([ -n "${boot_entry}" ] && cat "${boot_entry}" 2>&1 | tr '\n' '|')]"

    # Expected result 7: driver modules for the new version exist.
    module_count=$(find "/usr/lib/modules/${installed_version}" -name '*.ko*' 2>/dev/null | wc -l)
    test "${module_count}" -gt 0
    CHECK_RESULT $? 0 0 "no module files under /usr/lib/modules/${installed_version}"

    # Expected result 8: a loader entry for the new version is generated.
    shopt -s nullglob
    entries=(/boot/efi/loader/entries/*"${installed_version}"*.conf)
    test "${#entries[@]}" -ge 1
    CHECK_RESULT $? 0 0 "no /boot/efi/loader/entries/*${installed_version}*.conf found"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # The kernel this case installed is removed by rpm set difference, never by a
    # single hard-coded package name: the transaction may install linux-core,
    # linux-modules, linux-dtbs and the linux meta package, and leaving any of them
    # behind changes the state the next case runs on. The running kernel is excluded
    # by name - removing the kernel the machine is running from is never the restore.
    before_pkgs=$(cat "${TEST_DIR}/kernel-before-pkgs.log" 2>/dev/null)
    running_kernel=$(uname -r)
    restore_failed=0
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
        # post_test runs from the framework's EXIT trap, where the case's status has
        # already been decided; exiting 1 here is what makes the failed restore count
        # as this case's failure instead of a log line next to a green result.
        exit 1
    fi
}

main "$@"
