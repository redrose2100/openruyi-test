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

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    dnf check-update linux >"${TEST_DIR}/check-update.log" 2>&1
    check_rc=$?
    if [ "${check_rc}" -ne 100 ]; then
        LOG_WARN "skip: no kernel update is available in the configured repositories (rc=${check_rc})"
        exit 255
    fi
    esp_avail=$(df -m /boot/efi 2>/dev/null | awk 'NR==2 {print $4}')
    if [ -z "${esp_avail}" ] || [ "${esp_avail}" -lt 100 ]; then
        LOG_WARN "skip: /boot/efi has less than 100 MB free (avail=${esp_avail:-unknown} MB)"
        exit 255
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: the version that will be installed is recorded.
    dnf -q repoquery --upgrades linux --qf '%{version}-%{release}\n' 2>/dev/null | sort -V -u >"${TEST_DIR}/candidates.log"
    new_version=$(tail -n 1 "${TEST_DIR}/candidates.log")
    test -n "${new_version}"
    CHECK_RESULT $? 0 0 "no upgrade candidate version found: $(cat "${TEST_DIR}/candidates.log")"

    # Expected result 2: the update completes without error.
    dnf -y update linux >"${TEST_DIR}/update.log" 2>&1
    update_rc=$?
    test "${update_rc}" -eq 0 && ! grep -qiE "^Error|Transaction failed" "${TEST_DIR}/update.log"
    CHECK_RESULT $? 0 0 "kernel update failed, rc=${update_rc}: $(tail -n 10 "${TEST_DIR}/update.log")"

    # Expected result 3: the newest installed kernel equals the recorded new version.
    installed_version=$(rpm -q --qf '%{version}-%{release}\n' linux | sort -V | tail -n 1)
    test "${installed_version}" = "${new_version}"
    CHECK_RESULT $? 0 0 "installed kernel '${installed_version}' != candidate '${new_version}'"

    # Expected result 4: the kernel body and companion subpackages are installed.
    rpm -q linux >/dev/null 2>&1
    body_rc=$?
    subpkg_count=$(rpm -qa 2>/dev/null | grep -cE "^linux-(core|modules|dtbs)-")
    test "${body_rc}" -eq 0 && test "${subpkg_count}" -gt 0
    CHECK_RESULT $? 0 0 "kernel body or companion subpackages missing: body_rc=${body_rc} subpkgs=${subpkg_count}"

    # Expected result 5: ESP linux and initrd exist and are non-empty.
    test -s "/boot/efi/${installed_version}/linux" && test -s "/boot/efi/${installed_version}/initrd"
    CHECK_RESULT $? 0 0 "ESP image or initrd for ${installed_version} is missing/empty"

    # Expected result 6: driver modules for the new version exist.
    module_count=$(find "/usr/lib/modules/${installed_version}" -name '*.ko*' 2>/dev/null | wc -l)
    test "${module_count}" -gt 0
    CHECK_RESULT $? 0 0 "no module files under /usr/lib/modules/${installed_version}"

    # Expected result 7: a loader entry for the new version is generated.
    shopt -s nullglob
    entries=(/boot/efi/loader/entries/*"${installed_version}"*.conf)
    test "${#entries[@]}" -ge 1
    CHECK_RESULT $? 0 0 "no /boot/efi/loader/entries/*${installed_version}*.conf found"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
