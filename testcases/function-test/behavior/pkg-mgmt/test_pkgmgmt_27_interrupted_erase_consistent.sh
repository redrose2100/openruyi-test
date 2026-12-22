#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : pkg-mgmt B05: a killed erase keeps the package fully installed and verifiable
# @TC     : TC-FT-PKG-27

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_27_interrupted_erase_consistent"
MARKER="/run/oeft-slow.erase"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rm -f "${MARKER}"
    rpmbuild_tree || exit 1
    # %preun 睡在 unlink 之前：杀在这里，包的文件与 rpmdb 条目都应当完整保留。
    cat >"${RPM_TOPDIR}/SPECS/oeft-slow.spec" <<'SPEC'
Name:           oeft-slow
Version:        1.0
Release:        1
Summary:        interrupted erase fixture
License:        MIT
BuildArch:      noarch

%description
Sleeps in %preun so the erase can be killed.

%install
mkdir -p %{buildroot}/opt/oeft/slow
printf 'payload\n' > %{buildroot}/opt/oeft/slow/file

%preun
touch /run/oeft-slow.erase
sleep 30

%files
/opt/oeft/slow/file
SPEC
    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-slow.spec" || {
        LOG_ERROR "Precondition failed: cannot build fixture ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    }
    RPM_FILE=$(rpmbuild_find 'oeft-slow-1.0-1*.rpm')
    if [ -z "${RPM_FILE}" ]; then
        LOG_ERROR "Precondition failed: rpm file not found"
        exit 1
    fi
    dnf -y install "${RPM_FILE}" >"${TEST_DIR}/install.log" 2>&1
    if ! rpm -q oeft-slow >/dev/null 2>&1; then
        LOG_ERROR "Precondition failed: oeft-slow did not install: $(tail -n 5 "${TEST_DIR}/install.log" | tr '\n' ' ')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y remove oeft-slow >"${TEST_DIR}/erase.log" 2>&1 &
    dnf_pid=$!
    reached=0
    for _try in $(seq 1 60); do
        if [ -e "${MARKER}" ]; then
            reached=1
            break
        fi
        sleep 1
    done
    proc_kill_pids $(proc_pids_by_name dnf) 2>/dev/null
    proc_kill_pids $(proc_pids_by_name rpm) 2>/dev/null
    wait "${dnf_pid}" 2>/dev/null
    rm -f "${MARKER}"
    if [ "${reached}" -ne 1 ]; then
        LOG_ERROR "erase never reached %preun: $(tr '\n' ' ' <"${TEST_DIR}/erase.log" | tail -c 400)"
    fi
    sleep 2

    rpm -q oeft-slow >"${TEST_DIR}/q.out" 2>&1
    q_rc=$?
    rpm -V oeft-slow >"${TEST_DIR}/verify.out" 2>&1
    verify_rc=$?
    verify_out=$(tr '\n' '|' <"${TEST_DIR}/verify.out")
    file_state="absent"
    [ -e /opt/oeft/slow/file ] && file_state="present"

    assert_eq "rpm_q_rc=${q_rc} verify_rc=${verify_rc} output=${verify_out:-<empty>} file=${file_state}" \
        "rpm_q_rc=0 verify_rc=0 output=<empty> file=present" \
        "killed erase must roll back to the fully installed state (rpmdb + files intact)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${MARKER}"
    proc_kill_pids $(proc_pids_by_name dnf) 2>/dev/null
    proc_kill_pids $(proc_pids_by_name rpm) 2>/dev/null
    rpm -e oeft-slow >/dev/null 2>&1
    rm -rf /opt/oeft/slow /var/cache/dnf/*.pid
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
