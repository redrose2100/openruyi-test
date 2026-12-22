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
# @Desc   : pkg-mgmt B05: the transaction engine accepts a new repo transaction after a kill
# @TC     : TC-FT-PKG-29

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=360
TEST_DIR="/tmp/ft_pkgmgmt_29_transaction_engine_recovers"
MARKER="/run/oeft-slow.pre"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rm -f "${MARKER}"
    pick_repo_pkg tree zip bc unzip || exit 1
    rpmbuild_tree || exit 1
    cat >"${RPM_TOPDIR}/SPECS/oeft-slow.spec" <<'SPEC'
Name:           oeft-slow
Version:        1.0
Release:        1
Summary:        stale-lock fixture
License:        MIT
BuildArch:      noarch

%description
Sleeps in %pre so the transaction can be killed while the rpmdb lock is held.

%pre
touch /run/oeft-slow.pre
sleep 30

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

    dnf -y install "${RPM_FILE}" >"${TEST_DIR}/killed.log" 2>&1 &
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
        LOG_ERROR "transaction never reached %pre: $(tr '\n' ' ' <"${TEST_DIR}/killed.log" | tail -c 400)"
    fi
    sleep 2
    rpm -q oeft-slow >/dev/null 2>&1
    killed_rc=$?
    first_state="absent"
    [ "${killed_rc}" -eq 0 ] && first_state="present"

    # 新事务必须立即能拿到锁并完成；卡在 stale lock 上会在这里超时。
    timeout 240 dnf -y install "${PICK_PKG}" >"${TEST_DIR}/next.log" 2>&1
    next_rc=$?
    rpm -q "${PICK_PKG}" >/dev/null 2>&1
    q_rc=$?
    detail=$(tail -n 3 "${TEST_DIR}/next.log" | tr '\n' '|')
    LOG_INFO "next transaction evidence: ${detail}"

    assert_eq "killed_transaction=${first_state} next_transaction=${next_rc} package_rc=${q_rc}" \
        "killed_transaction=absent next_transaction=0 package_rc=0" \
        "after a killed transaction, a new dnf transaction must not be blocked by a stale lock"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${MARKER}"
    proc_kill_pids $(proc_pids_by_name dnf) 2>/dev/null
    proc_kill_pids $(proc_pids_by_name rpm) 2>/dev/null
    rpm -e oeft-slow >/dev/null 2>&1
    dnf -y remove "${PICK_PKG}" >/dev/null 2>&1
    rm -rf /opt/oeft/slow /var/cache/dnf/*.pid
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
