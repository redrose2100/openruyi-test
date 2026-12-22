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
# @Desc   : pkg-mgmt B05: after a killed install the same transaction can be retried successfully
# @TC     : TC-FT-PKG-26

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=360
TEST_DIR="/tmp/ft_pkgmgmt_26_interrupted_install_retry"
MARKER="/run/oeft-slow.pre"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rm -f "${MARKER}"
    rpmbuild_tree || exit 1
    # marker 存在时不再睡：第一次尝试被杀死后，重试必须能立即完成。
    cat >"${RPM_TOPDIR}/SPECS/oeft-slow.spec" <<'SPEC'
Name:           oeft-slow
Version:        1.0
Release:        1
Summary:        retry after interrupt fixture
License:        MIT
BuildArch:      noarch

%description
Sleeps only on the first %pre, so the retry is not blocked again.

%pre
if [ ! -e /run/oeft-slow.pre ]; then
    touch /run/oeft-slow.pre
    sleep 30
fi

%install
mkdir -p %{buildroot}/opt/oeft/slow
printf 'payload\n' > %{buildroot}/opt/oeft/slow/file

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
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_FILE}" >"${TEST_DIR}/first.log" 2>&1 &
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
    if [ "${reached}" -ne 1 ]; then
        LOG_ERROR "first transaction never reached %pre: $(tr '\n' ' ' <"${TEST_DIR}/first.log" | tail -c 400)"
    fi
    sleep 2
    rpm -q oeft-slow >/dev/null 2>&1
    q_rc=$?
    first_state="absent"
    [ "${q_rc}" -eq 0 ] && first_state="present"
    [ "${first_state}" = "present" ] && LOG_ERROR "first install was not interrupted (package already installed)"

    timeout 240 dnf -y install "${RPM_FILE}" >"${TEST_DIR}/retry.log" 2>&1
    retry_rc=$?
    rpm -V oeft-slow >"${TEST_DIR}/verify.out" 2>&1
    verify_rc=$?
    content=$(head -n 1 /opt/oeft/slow/file 2>/dev/null)

    assert_eq "first=${first_state} retry=${retry_rc} verify_rc=${verify_rc} content=${content:-<missing>}" \
        "first=absent retry=0 verify_rc=0 content=payload" \
        "re-running the transaction after a kill must install oeft-slow completely"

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
