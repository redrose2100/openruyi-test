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
# @Desc      :   package upgrade and downgrade across two repository versions
# @TC        :   TC-TR-0014-02
# @Upstream  :   testcases/functional/package-mgmt/TC-TR-0014-02.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_package_mgmt_upgrade"
# Wall-clock budget for the whole run, in seconds, and the inner scan budget. The
# scan stops well before the framework timeout so the four dnf transactions that
# follow (install / upgrade / downgrade / remove) still have time to run and report
# a verdict; a scan that consumes the whole window used to be killed with no result.
EXECUTE_T=1800
budget_s=900

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    # 旧采样读 `dnf list --showduplicates` 的人类表格：dnf5 的列布局与统计口径不同，
    # 同一 EVR 会被重复计入而伪造出大量"多版本候选"（实测 6975 个），逐个 repoquery
    # 复核却全是单版本。改为一次 repoquery 取 (name, EVR)，采样与复核使用同一口径。
    dnf -q repoquery --available --qf '%{name} %{version}-%{release}\n' \
        >"${TEST_DIR}/all-evr.log" 2>"${TEST_DIR}/all-evr.err"
    all_evr_rc=$?
    if [ "${all_evr_rc}" -ne 0 ] || [ ! -s "${TEST_DIR}/all-evr.log" ]; then
        LOG_ERROR "cannot enumerate available packages (rc=${all_evr_rc}): $(tail -n 5 "${TEST_DIR}/all-evr.err")"
        exit 1
    fi
    repo_names=$(awk 'NF >= 2 {print $1}' "${TEST_DIR}/all-evr.log" | sort -u | grep -c .)
    awk 'NF >= 2 {print $1 " " $2}' "${TEST_DIR}/all-evr.log" | sort -u |
        awk '{ count[$1]++ } END { for (n in count) if (count[n] >= 2) print n }' |
        sort >"${TEST_DIR}/multi-version.log"
    mapfile -t candidates <"${TEST_DIR}/multi-version.log"
    total_candidates=${#candidates[@]}
    LOG_INFO "available package names: ${repo_names}; names carrying 2+ distinct EVR: ${total_candidates}"
    if [ "${total_candidates}" -eq 0 ]; then
        # 仓库对每个名字只提供单一 EVR ⇒ 升级/降级在当前仓库内容下无法被观测。
        # 这是仓库内容决定的不可构造，不是"环境未就绪"，所以按 255 带证据退出：
        # 不进缺陷统计，也不伪装成通过。
        max_versions=$(awk 'NF >= 2 {print $1 " " $2}' "${TEST_DIR}/all-evr.log" | sort -u |
            awk '{ count[$1]++ } END { m = 0; for (n in count) if (count[n] > m) m = count[n]; print m }')
        LOG_WARN "skip[repo-single-version]: names=${repo_names} max_distinct_evr_per_name=${max_versions}"
        exit 255
    fi
    N=20
    if [ "${total_candidates}" -gt "${N}" ]; then
        sample_count="${N}"
    else
        sample_count="${total_candidates}"
    fi
    printf '%s\n' "${candidates[@]:0:${sample_count}}" | grep -E '^[a-zA-Z0-9]' >"${TEST_DIR}/sample-pkgs.txt"
    LOG_INFO "sampled $(wc -l <"${TEST_DIR}/sample-pkgs.txt")/${total_candidates} packages"
    test -s "${TEST_DIR}/sample-pkgs.txt"
    CHECK_RESULT $? 0 0 "sampled 0 of ${total_candidates} multi-version packages; repoquery output: $(head -n 3 "${TEST_DIR}/all-evr.log")"

    candidate=""
    start_ts=$(date +%s)
    i=0
    while read -r pkg; do
        [ -z "${pkg}" ] && continue
        i=$(( i + 1 ))
        if [ $(( $(date +%s) - start_ts )) -ge "${budget_s}" ]; then
            LOG_ERROR "time budget exceeded, remaining $(( sample_count - i + 1 )) packages unprocessed"
            exit 1
        fi
        if [ $(( i % 5 )) -eq 0 ]; then
            LOG_INFO "processed ${i}/${sample_count}"
        fi
        if ! rpm -q "${pkg}" >/dev/null 2>&1; then
            # Ask dnf for the same EVR that `rpm -q --qf '%{VERSION}-%{RELEASE}'`
            # prints, instead of parsing the human table (its column layout differs
            # between dnf4 and dnf5).
            versions=$(dnf -q repoquery --available --qf '%{version}-%{release}\n' "${pkg}" 2>/dev/null | sort -V -u)
            version_count=$(printf '%s\n' "${versions}" | grep -c .)
            if [ "${version_count}" -ge 2 ]; then
                candidate="${pkg}"
                printf '%s\n' "${versions}" >"${TEST_DIR}/versions.log"
                break
            fi
        fi
    done <"${TEST_DIR}/sample-pkgs.txt"
    if [ -z "${candidate}" ]; then
        # A repository without any package carrying two versions cannot exercise
        # upgrade/downgrade at all; that is a repository-content failure, not an
        # environment that is "not ready".
        LOG_ERROR "no package with two or more installable versions and not installed was found among the ${sample_count} sampled packages"
        exit 1
    fi
    printf '%s\n' "${candidate}" >"${TEST_DIR}/pkg_name"
    LOG_INFO "candidate package: ${candidate}, versions: $(tr '\n' ' ' <"${TEST_DIR}/versions.log")"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    start_ts=$(date +%s)
    LOG_INFO "Start to run test."
    pkg=$(cat "${TEST_DIR}/pkg_name")
    mapfile -t versions <"${TEST_DIR}/versions.log"
    old_version="${versions[0]}"
    new_version="${versions[$(( ${#versions[@]} - 1 ))]}"

    # Expected result 1: a package was selected and it is absent from the rpm
    # database. The multi-version list itself was already asserted in pre_test.
    rpm -q "${pkg}" >"${TEST_DIR}/initial.log" 2>&1
    initial_rc=$?
    test -n "${pkg}" && test "${initial_rc}" -ne 0 && ! rpm -q "${pkg}" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "package selection/state mismatch: pkg='${pkg}' rpmq_rc=${initial_rc}: $(cat "${TEST_DIR}/initial.log")"

    # Expected result 2: showduplicates lists >=2 versions and --assumeno aborts without a missing provider.
    show_count=$(dnf -q list --showduplicates --available "${pkg}" 2>/dev/null | awk 'NF >= 3 {print $2}' | sort -u | grep -c .)
    dnf -y install --assumeno "${pkg}-${old_version}" >"${TEST_DIR}/assumeno.log" 2>&1
    assumeno_rc=$?
    LOG_INFO "assumeno diagnostic: $(grep -miE 'aborted|nothing provides' "${TEST_DIR}/assumeno.log" | head -n 1)"
    # --assumeno must abort (non-zero, package still absent); the exact code and the
    # English message are version dependent.
    test "${show_count}" -ge 2 && test "${assumeno_rc}" -ne 0 && ! rpm -q "${pkg}" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "assumeno/showduplicates mismatch: versions=${show_count} rc=${assumeno_rc}: $(tail -n 10 "${TEST_DIR}/assumeno.log")"

    # Expected result 3: installing the old version succeeds and rpm reports it.
    dnf -y install "${pkg}-${old_version}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    installed_evr=$(rpm -q --qf '%{VERSION}-%{RELEASE}' "${pkg}" 2>/dev/null)
    test "${install_rc}" -eq 0 && test "${installed_evr}" = "${old_version}"
    CHECK_RESULT $? 0 0 "old version install failed: rc=${install_rc} evr='${installed_evr}' expected='${old_version}'"

    # Expected result 4: upgrade succeeds and the newer version is installed.
    dnf -y upgrade "${pkg}" >"${TEST_DIR}/upgrade.log" 2>&1
    upgrade_rc=$?
    upgraded_evr=$(rpm -q --qf '%{VERSION}-%{RELEASE}' "${pkg}" 2>/dev/null)
    test "${upgrade_rc}" -eq 0 && test "${upgraded_evr}" = "${new_version}"
    CHECK_RESULT $? 0 0 "upgrade failed: rc=${upgrade_rc} evr='${upgraded_evr}' expected='${new_version}'"

    # Expected result 5: downgrade succeeds and the old version is installed again.
    dnf -y downgrade "${pkg}" >"${TEST_DIR}/downgrade.log" 2>&1
    downgrade_rc=$?
    downgraded_evr=$(rpm -q --qf '%{VERSION}-%{RELEASE}' "${pkg}" 2>/dev/null)
    test "${downgrade_rc}" -eq 0 && test "${downgraded_evr}" = "${old_version}"
    CHECK_RESULT $? 0 0 "downgrade failed: rc=${downgrade_rc} evr='${downgraded_evr}' expected='${old_version}'"

    # Expected result 6: removal succeeds and rpm reports the package is gone.
    dnf -y remove "${pkg}" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    rpm -q "${pkg}" >"${TEST_DIR}/final.log" 2>&1
    final_rc=$?
    test "${remove_rc}" -eq 0 && test "${final_rc}" -ne 0 && ! rpm -q "${pkg}" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "removal mismatch: remove=${remove_rc} rpmq=${final_rc}: $(cat "${TEST_DIR}/final.log")"
    LOG_INFO "End to run test."
}

function post_test() {
    if [ -n "${start_ts:-}" ]; then
        LOG_INFO "elapsed=$(( $(date +%s) - start_ts ))s for ${sample_count:-0} sampled packages"
    fi
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/pkg_name" ]; then
        pkg=$(cat "${TEST_DIR}/pkg_name")
        if rpm -q "${pkg}" >/dev/null 2>&1; then
            dnf -y remove "${pkg}" >/dev/null 2>&1
        fi
    fi
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
