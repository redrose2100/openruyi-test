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
# @Desc      :   kernel update keeps the running kernel, modules and boot entry
# @TC        :   TC-TR-0001-01
# @Upstream  :   testcases/functional/kernel/TC-TR-0001-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_kernel_update_keep"

# Wall-clock budget for this case, in seconds. Three dnf network steps are each
# bounded at 600s (check-update in pre_test, check-update and update in run_test:
# 3 x 600 = 1800), and the module/loader/ESP checks cost seconds. 2100 leaves 300s
# for startup plus those checks; without the declaration the framework's 30m
# default would kill a slow repo in the middle of the update.
EXECUTE_T=2100
# Must stay equal to the framework timeout above: change both together.
budget_s=2100

# The installed kernel package set, as NEVRAs. Both the baseline and the
# post-case comparison use this, so "unchanged" means the rpm database says so.
function kernel_pkg_set() {
    rpm -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n' |
        grep -E '^linux(-core|-modules|-modules-extra|-dtbs|-headers)?-[0-9]' | sort
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    kernel_pkg_set >"${TEST_DIR}/kernel-before-pkgs.log"
    timeout 600 dnf check-update linux >"${TEST_DIR}/check-update.log" 2>&1
    check_rc=$?
    if [ "${check_rc}" -ne 100 ]; then
        LOG_WARN "skip: no kernel update is available in the configured repositories (rc=${check_rc})"
        exit 255
    fi
    # A kernel package installed without its module tree under /usr/lib/modules is a
    # defect of the image under test, not a missing precondition: this case's whole
    # claim is that an update keeps the running kernel usable. The old test only
    # required a directory to exist (and short-circuited on modules.dep), so an empty
    # /usr/lib/modules/<ver> passed. Both the directory and its module files are now
    # asserted, and a miss is red.
    running_modules="/usr/lib/modules/$(uname -r)"
    running_module_files=$(find "${running_modules}" -name '*.ko*' 2>/dev/null | wc -l)
    test -d "${running_modules}" && test "${running_module_files}" -gt 0
    CHECK_RESULT $? 0 0 "the running kernel $(uname -r) has no module tree: dir='${running_modules}' exists=$([ -d "${running_modules}" ] && echo yes || echo no) ko_files=${running_module_files}"
    esp_avail=$(df -m /boot/efi 2>/dev/null | awk 'NR==2 {print $4}')
    if [ -z "${esp_avail}" ] || [ "${esp_avail}" -lt 100 ]; then
        LOG_WARN "skip: /boot/efi has less than 100 MB free (avail=${esp_avail:-unknown} MB)"
        exit 255
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    version=$(uname -r)

    # Expected result 1: an upgradeable kernel version is printed.
    timeout 600 dnf check-update linux >"${TEST_DIR}/check-update-run.log" 2>&1
    check_rc=$?
    test "${check_rc}" -eq 100 && grep -q "linux" "${TEST_DIR}/check-update-run.log"
    CHECK_RESULT $? 0 0 "no upgradeable linux package, rc=${check_rc}: $(tail -n 5 "${TEST_DIR}/check-update-run.log")"

    # Expected result 2: the running version and its package list are recorded.
    rpm -qa | grep linux | grep "${version}" | sort >"${TEST_DIR}/packages-before.log"
    test "$(wc -l <"${TEST_DIR}/packages-before.log")" -gt 0
    CHECK_RESULT $? 0 0 "no package recorded for running kernel ${version}"

    # Expected result 3: the kernel update completes without error.
    timeout 600 dnf -y update linux >"${TEST_DIR}/update.log" 2>&1
    update_rc=$?
    test "${update_rc}" -eq 0 && ! grep -qiE "^Error|Transaction failed" "${TEST_DIR}/update.log"
    CHECK_RESULT $? 0 0 "kernel update failed, rc=${update_rc}: $(tail -n 10 "${TEST_DIR}/update.log")"

    # Expected result 4: the update installed a kernel NEVRA that was not installed
    # before. rc=0 plus "no Error/Transaction failed" is not proof of anything: when
    # there is nothing to upgrade, dnf prints "Nothing to do" and still exits 0, and
    # every later assertion about the running kernel then passes having tested nothing.
    # The rpm database is the fact source: /usr/lib/modules can keep a stale directory
    # from an earlier run, while an installed NEVRA cannot appear without a transaction.
    kernel_pkg_set >"${TEST_DIR}/kernel-after-pkgs.log"
    new_pkgs=$(awk 'NR == FNR { seen[$0] = 1; next } !($0 in seen)' \
        "${TEST_DIR}/kernel-before-pkgs.log" "${TEST_DIR}/kernel-after-pkgs.log")
    nothing_to_do=$(grep -i "nothing to do" "${TEST_DIR}/update.log" | tail -n 1)
    test -n "${new_pkgs}"
    CHECK_RESULT $? 0 0 "dnf update returned rc=0 but installed no new kernel NEVRA${nothing_to_do:+; dnf said: ${nothing_to_do}}; before=[$(tr '\n' ' ' <"${TEST_DIR}/kernel-before-pkgs.log")] after=[$(tr '\n' ' ' <"${TEST_DIR}/kernel-after-pkgs.log")]"

    # Expected result 5: the old kernel package list is unchanged.
    rpm -qa | grep linux | grep "${version}" | sort >"${TEST_DIR}/packages-after.log"
    diff -q "${TEST_DIR}/packages-before.log" "${TEST_DIR}/packages-after.log" >/dev/null
    CHECK_RESULT $? 0 0 "running kernel packages changed: $(diff -u "${TEST_DIR}/packages-before.log" "${TEST_DIR}/packages-after.log")"

    # Boot entry and ESP forensics collected before the assertions. Logging only:
    # a missing entry for the running version and a missing entry for the version
    # this case installed mean different things, so both are recorded.
    entry_conf=$(ls -1 /boot/efi/loader/entries/*"${version}"*.conf 2>/dev/null | head -n 1)
    # The resolved ESP paths below are read out of this file, so an empty value would
    # silently turn every later ESP assertion into "unresolved path" noise. Missing
    # loader entry for the running kernel = loader entry missing = red.
    test -n "${entry_conf}"
    CHECK_RESULT $? 0 0 "loader entry missing for the running kernel ${version}: no /boot/efi/loader/entries/*${version}*.conf (ls=$(ls -1 /boot/efi/loader/entries 2>&1 | head -n 20 | tr '\n' ' '))"
    LOG_INFO "boot entry: ${entry_conf:-<none>}"
    [ -n "${entry_conf}" ] && while IFS= read -r line; do LOG_INFO "  ${line}"; done <"${entry_conf}"
    LOG_INFO "ESP dir listing: $(ls -ld /boot/efi 2>&1)"
    LOG_INFO "ESP version dir: $(ls -1 /boot/efi/"${version}"/ 2>&1 | head -n 20)"
    LOG_INFO "vmlinuz candidates: $(find /boot -maxdepth 3 -name 'vmlinuz*' 2>/dev/null | head -n 10)"
    new_ver=$(ls -1 /usr/lib/modules 2>/dev/null | grep -vxF "${version}" | sort -V | tail -n 1)
    # The update's own outcome: the module tree of a version other than the running
    # one must have appeared. Logging new_ver was not an assertion - an empty value
    # meant the update added nothing and every later check still passed.
    test -n "${new_ver}" && test "${new_ver}" != "${version}"
    CHECK_RESULT $? 0 0 "the update did not add a module tree for another kernel version: new_ver='${new_ver}' running='${version}' dirs=[$(ls -1 /usr/lib/modules 2>/dev/null | tr '\n' ' ')] update_tail=[$(tail -n 5 "${TEST_DIR}/update.log" | tr '\n' '|')]"
    for v in "${version}" "${new_ver:-}"; do
        [ -z "${v}" ] && continue
        LOG_INFO "ESP check for version ${v}: $(ls -1 /boot/efi/"${v}"/ 2>&1 | head -n 20)"
        LOG_INFO "ESP image for version ${v}: $(ls -l /boot/efi/"${v}"/linux 2>&1)"
    done

    # The ESP path is named by the boot entry, not by the running version: 179's
    # entry carries `linux     /openruyi/7.3.6-1.0_575.1.or/linux` and
    # `initrd    /openruyi/7.3.6-1.0_575.1.or/initrd`, while /boot/efi/7.3.6-1.0_575.1.or/
    # does not exist. Resolve both from the entry, then assert the resolved files.
    linux_rel=$(awk '$1=="linux"{print $2}' "${entry_conf}" 2>/dev/null | head -n 1)
    initrd_rel=$(awk '$1=="initrd"{print $2}' "${entry_conf}" 2>/dev/null | head -n 1)
    LOG_INFO "boot entry linux line: linux ${linux_rel:-<missing>}"
    LOG_INFO "boot entry initrd line: initrd ${initrd_rel:-<missing>}"
    esp_linux=""
    esp_initrd=""
    [ -n "${linux_rel}" ] && esp_linux="/boot/efi${linux_rel}"
    [ -n "${initrd_rel}" ] && esp_initrd="/boot/efi${initrd_rel}"
    LOG_INFO "resolved ESP paths: linux='${esp_linux:-<unresolved>}' initrd='${esp_initrd:-<unresolved>}'"

    # Expected result 6: a loader entry for the running version exists.
    shopt -s nullglob
    entries=(/boot/efi/loader/entries/*"${version}"*.conf)
    test "${#entries[@]}" -ge 1
    CHECK_RESULT $? 0 0 "no /boot/efi/loader/entries/*${version}*.conf found"

    # Expected result 7: the resolved ESP linux and initrd are present and non-empty.
    test -n "${esp_linux}" && test -s "${esp_linux}"
    CHECK_RESULT $? 0 0 "ESP image for ${version} is missing/empty: '${esp_linux}' (entry=${entry_conf:-<none>}, line='linux ${linux_rel:-<missing>}')"
    test -n "${esp_initrd}" && test -s "${esp_initrd}"
    CHECK_RESULT $? 0 0 "ESP initrd for ${version} is missing/empty: '${esp_initrd}' (entry=${entry_conf:-<none>}, line='initrd ${initrd_rel:-<missing>}')"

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
    # A restore that did not happen is this case's own result, not a note: the
    # framework runs post_test from its EXIT trap, so CHECK_RESULT alone would print
    # the failure after the exit code was already fixed. The counter is incremented
    # for the report and the shell is exited 1 below, which is what the platform
    # reads. run_test is not the place for it: removal happens here, after it.
    restore_failed=0
    before_pkgs=$(cat "${TEST_DIR}/kernel-before-pkgs.log" 2>/dev/null)
    if [ -n "${before_pkgs}" ]; then
        # The removal list comes from the rpm database, not from the dnf
        # transcript. 6d8b58514 parsed "Installing ..." lines out of update.log;
        # when that parse returns nothing, or only the linux meta package while
        # linux-core/-modules/-dtbs stay installed, nothing or too little is
        # removed and 179's "did not return to the pre-case state" is what is
        # left. The set difference cannot miss a package installed by the
        # transaction, and repeating it absorbs a partial or blocked removal.
        attempt=0
        extra_pkgs=$(printf '%s\n' "$(kernel_pkg_set)" | grep -vxF "${before_pkgs}")
        while [ -n "${extra_pkgs}" ] && [ "${attempt}" -lt 3 ]; do
            attempt=$((attempt + 1))
            dnf -y remove ${extra_pkgs} >"${TEST_DIR}/remove-new-kernels-${attempt}.log" 2>&1
            remove_rc=$?
            LOG_INFO "removal attempt ${attempt}: rc=${remove_rc}, packages=$(printf '%s ' ${extra_pkgs})"
            if [ "${remove_rc}" -ne 0 ]; then
                LOG_WARN "dnf remove failed on attempt ${attempt}: $(tail -n 5 "${TEST_DIR}/remove-new-kernels-${attempt}.log")"
            fi
            extra_pkgs=$(printf '%s\n' "$(kernel_pkg_set)" | grep -vxF "${before_pkgs}")
        done
        now_pkgs=$(kernel_pkg_set)
        if [ "${now_pkgs}" != "${before_pkgs}" ]; then
            restore_failed=1
            CHECK_RESULT "${now_pkgs}" "${before_pkgs}" 1 "kernel package set did not return to the pre-case state after ${attempt} removal attempt(s): extra='$(printf '%s ' ${extra_pkgs})' missing='$(printf '%s\n' "${before_pkgs}" | grep -vxF "${now_pkgs}" | tr '\n' ' ')'"
        fi
    fi
    modprobe -r dummy >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
    if [ "${restore_failed}" -ne 0 ]; then
        # exit 1 inside the EXIT trap overrides the status the case would report; a
        # failed restore must be reported as this case's failure, never as a pass.
        exit 1
    fi
}

main "$@"
