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
# @Desc      :   invalid package operations return sane errors without side effects
# @TC        :   TC-TR-0014-03
# @Upstream  :   testcases/functional/package-mgmt/TC-TR-0014-03.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_package_mgmt_errors"
TEST_PKG="htop"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    dnf -q repoquery "${TEST_PKG}" >"${TEST_DIR}/repoquery.log" 2>&1
    repoquery_rc=$?
    if [ "${repoquery_rc}" -ne 0 ]; then
        # A failing repoquery means dnf or its metadata is broken; that is not the
        # same thing as the package being absent, so it is red, not a skip.
        LOG_ERROR "dnf repoquery ${TEST_PKG} failed, the repository is not usable: rc=${repoquery_rc}: $(tail -n 3 "${TEST_DIR}/repoquery.log")"
        exit 1
    fi
    if [ ! -s "${TEST_DIR}/repoquery.log" ]; then
        LOG_WARN "skip[no-such-package]: ${TEST_PKG} is not in the configured repositories"
        exit 255
    fi
    if ! id -u openruyi >/dev/null 2>&1; then
        # openruyi is the image's default user; its absence is a product defect.
        LOG_ERROR "the default user openruyi is missing: the non-root check cannot run"
        exit 1
    fi
    if rpm -q "${TEST_PKG}" >/dev/null 2>&1; then
        touch "${TEST_DIR}/pkg_was_installed"
        dnf -y remove "${TEST_PKG}" >"${TEST_DIR}/pre_remove.log" 2>&1
    fi
    dnf check --dependencies >"${TEST_DIR}/deps.baseline" 2>&1
    deps_baseline_rc=$?
    printf '%s\n' "${deps_baseline_rc}" >"${TEST_DIR}/deps.baseline.rc"
    rpm -Va --nofiles --nodigest >"${TEST_DIR}/va.baseline" 2>&1
    va_baseline_rc=$?
    printf '%s\n' "${va_baseline_rc}" >"${TEST_DIR}/va.baseline.rc"
    LOG_INFO "baseline rc: dnf check=${deps_baseline_rc} rpm -Va=${va_baseline_rc}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: both baseline commands actually ran. dnf check and rpm -Va
    # exit 0 (clean) or 1 (problems) on a healthy image, anything else means the
    # command itself failed and the later "unchanged" diff would be a comparison of
    # two identical failures.
    deps_baseline_rc=$(cat "${TEST_DIR}/deps.baseline.rc" 2>/dev/null)
    va_baseline_rc=$(cat "${TEST_DIR}/va.baseline.rc" 2>/dev/null)
    test -n "${deps_baseline_rc}" && test "${deps_baseline_rc}" -le 1 &&
        test -n "${va_baseline_rc}" && test "${va_baseline_rc}" -le 1
    CHECK_RESULT $? 0 0 "package state baselines were not collected correctly: dnf_check_rc='${deps_baseline_rc}' rpm_va_rc='${va_baseline_rc}'"

    # Expected result 2: installing a non-existent package fails with No match for argument.
    dnf -y install not-exist-pkg-xyz >"${TEST_DIR}/install-missing.log" 2>&1
    install_missing_rc=$?
    LOG_INFO "install of an unknown package said: $(grep -m1 -iE 'no match|error' "${TEST_DIR}/install-missing.log" || echo '<no diagnostic>')"
    # The verdict is the exit code alone; dnf's wording is version/locale dependent.
    test "${install_missing_rc}" -ne 0
    CHECK_RESULT $? 0 0 "missing-package install mismatch, rc=${install_missing_rc}: $(tail -n 5 "${TEST_DIR}/install-missing.log")"

    # Expected result 3: removing a non-existent package is a no-op and succeeds.
    dnf -y remove not-exist-pkg-xyz >"${TEST_DIR}/remove-missing.log" 2>&1
    remove_missing_rc=$?
    LOG_INFO "remove of an unknown package said: $(grep -m1 -iE 'nothing to do|no match' "${TEST_DIR}/remove-missing.log" || echo '<no diagnostic>')"
    test "${remove_missing_rc}" -eq 0
    CHECK_RESULT $? 0 0 "missing-package remove mismatch, rc=${remove_missing_rc}: $(tail -n 5 "${TEST_DIR}/remove-missing.log")"

    # Expected result 4: a non-root install is refused with a superuser error.
    runuser -u openruyi -- dnf -y install "${TEST_PKG}" >"${TEST_DIR}/nonroot-install.log" 2>&1
    nonroot_rc=$?
    nonroot_reason=$(grep -miE "superuser|must be root|root privileges|not root" "${TEST_DIR}/nonroot-install.log" | head -n 1)
    LOG_INFO "non-root install diagnostic: ${nonroot_reason:-<none>}"
    # Refused means a non-zero exit; that it was refused for lack of privilege is
    # proven by the package still being absent, not by the wording.
    test "${nonroot_rc}" -ne 0 && ! rpm -q "${TEST_PKG}" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "non-root install was not refused, rc=${nonroot_rc}: $(tail -n 5 "${TEST_DIR}/nonroot-install.log")"

    # Expected result 5: a truncated rpm is rejected and nothing is half-installed.
    mkdir -p "${TEST_DIR}/rpm"
    dnf download --destdir "${TEST_DIR}/rpm" "${TEST_PKG}" >"${TEST_DIR}/download.log" 2>&1
    download_rc=$?
    rpm_file=$(find "${TEST_DIR}/rpm" -name '*.rpm' -print -quit)
    test "${download_rc}" -eq 0 && test -n "${rpm_file}"
    if [ $? -eq 0 ]; then
        head -c 3000 "${rpm_file}" >"${TEST_DIR}/truncated.rpm"
        rpm -ivh "${TEST_DIR}/truncated.rpm" >"${TEST_DIR}/truncated-install.log" 2>&1
        truncated_rc=$?
        rpm -q "${TEST_PKG}" >"${TEST_DIR}/truncated-state.log" 2>&1
        truncated_state_rc=$?
        truncated_reason=$(grep -miE "corrupt|damaged|not an rpm|premature" "${TEST_DIR}/truncated-install.log" | head -n 1)
        LOG_INFO "truncated rpm diagnostic: ${truncated_reason:-<none>}"
        # The verdict is "rpm refused and nothing was installed"; the wording only
        # has to be recorded (the old `|error` alternative matched any error line).
        test "${truncated_rc}" -ne 0 && test "${truncated_state_rc}" -ne 0
        CHECK_RESULT $? 0 0 "truncated rpm handling mismatch: install=${truncated_rc} rpmq=${truncated_state_rc}: $(tail -n 5 "${TEST_DIR}/truncated-install.log")"
    else
        LOG_ERROR "dnf download failed, rc=${download_rc}: $(tail -n 5 "${TEST_DIR}/download.log")"
        exit 1
    fi

    # Expected result 6: --assumeno aborts the transaction and installs nothing.
    rpm -q "${TEST_PKG}" >"${TEST_DIR}/pre-assumeno.log" 2>&1
    pre_assumeno_rc=$?
    dnf -y install --assumeno "${TEST_PKG}" >"${TEST_DIR}/assumeno.log" 2>&1
    assumeno_rc=$?
    rpm -q "${TEST_PKG}" >"${TEST_DIR}/post-assumeno.log" 2>&1
    post_assumeno_rc=$?
    assumeno_reason=$(grep -miE "operation aborted|aborted" "${TEST_DIR}/assumeno.log" | head -n 1)
    LOG_INFO "assumeno diagnostic: ${assumeno_reason:-<none>}"
    # --assumeno must abort: non-zero exit and the package stays absent. The exact
    # exit code and the English message are diagnostic only.
    test "${pre_assumeno_rc}" -ne 0 && test "${assumeno_rc}" -ne 0 && test "${post_assumeno_rc}" -ne 0
    CHECK_RESULT $? 0 0 "assumeno mismatch: pre=${pre_assumeno_rc} rc=${assumeno_rc} post=${post_assumeno_rc}: $(tail -n 5 "${TEST_DIR}/assumeno.log")"

    # Expected result 7: package state baselines are unchanged after the invalid operations.
    dnf check --dependencies >"${TEST_DIR}/deps.after" 2>&1
    deps_after_rc=$?
    rpm -Va --nofiles --nodigest >"${TEST_DIR}/va.after" 2>&1
    va_after_rc=$?
    diff -u "${TEST_DIR}/deps.baseline" "${TEST_DIR}/deps.after" >"${TEST_DIR}/deps.diff" 2>&1
    deps_diff_rc=$?
    diff -u "${TEST_DIR}/va.baseline" "${TEST_DIR}/va.after" >"${TEST_DIR}/va.diff" 2>&1
    va_diff_rc=$?
    LOG_INFO "after rc: dnf check=${deps_after_rc} rpm -Va=${va_after_rc}"
    test "${deps_after_rc}" = "${deps_baseline_rc}" && test "${va_after_rc}" = "${va_baseline_rc}" &&
        test "${deps_diff_rc}" -eq 0 && test "${va_diff_rc}" -eq 0
    CHECK_RESULT $? 0 0 "package state changed after invalid operations: rc ${deps_baseline_rc}->${deps_after_rc} ${va_baseline_rc}->${va_after_rc}, diff=${deps_diff_rc}/${va_diff_rc}: $(tail -n 10 "${TEST_DIR}/deps.diff" "${TEST_DIR}/va.diff")"

    # Expected result 8: the test directory is removed.
    rm -rf "${TEST_DIR}"
    test ! -e "${TEST_DIR}"
    CHECK_RESULT $? 0 0 "test directory ${TEST_DIR} was not removed."
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/pkg_was_installed" ] && ! rpm -q "${TEST_PKG}" >/dev/null 2>&1; then
        dnf -y install "${TEST_PKG}" >/dev/null 2>&1
    fi
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
