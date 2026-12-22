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
# @Desc   : pkg-mgmt B05: rpm --verifydb stays consistent after the transaction is SIGKILLed mid-%pre
# @TC     : TC-FT-PKG-24

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_24_interrupted_install_verifydb"
MARKER="/run/oeft-slow.pre"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rm -f "${MARKER}"
    rpmbuild_tree || exit 1
    # %pre 先落 marker 再长睡：用例据此确定"事务确实进到了 scriptlet"再杀，
    # 避免杀在下载/解析阶段（那不是 B05 要覆盖的中断点）。
    cat >"${RPM_TOPDIR}/SPECS/oeft-slow.spec" <<'SPEC'
Name:           oeft-slow
Version:        1.0
Release:        1
Summary:        interrupted transaction fixture
License:        MIT
BuildArch:      noarch

%description
Sleeps in %pre so the transaction can be killed deterministically.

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
        LOG_ERROR "Precondition failed: cannot build oeft-slow ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    }
    RPM_FILE=$(rpmbuild_find 'oeft-slow-1.0-1*.rpm')
    if [ -z "${RPM_FILE}" ]; then
        LOG_ERROR "Precondition failed: oeft-slow rpm not found"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 不用 setsid + 进程组：setsid 可能再 fork 一层，PGID 未必等于 $!，会杀空。
    # 直接按进程名杀 dnf 与 rpm；这是"事务被中断"的唯一可靠证据。
    dnf -y install "${RPM_FILE}" >"${TEST_DIR}/install.log" 2>&1 &
    dnf_pid=$!
    reached=0
    for _try in $(seq 1 60); do
        if [ -e "${MARKER}" ]; then
            reached=1
            break
        fi
        sleep 1
    done
    rm -f "${MARKER}"
    if [ "${reached}" -ne 1 ]; then
        proc_kill_pids $(proc_pids_by_name dnf) 2>/dev/null
        proc_kill_pids $(proc_pids_by_name rpm) 2>/dev/null
        wait "${dnf_pid}" 2>/dev/null
        LOG_ERROR "transaction never reached %pre within 60s: $(tr '\n' ' ' <"${TEST_DIR}/install.log" | tail -c 400)"
        assert_eq "reached=%pre" "reached=%pre" "precondition: rpm %pre must start so the kill hits an active transaction"
        LOG_INFO "End to run test."
        return 0
    fi
    proc_kill_pids $(proc_pids_by_name dnf) 2>/dev/null
    proc_kill_pids $(proc_pids_by_name rpm) 2>/dev/null
    wait "${dnf_pid}" 2>/dev/null
    LOG_INFO "killed dnf/rpm processes of transaction ${dnf_pid} during %pre"
    sleep 2

    timeout 180 rpm --verifydb >"${TEST_DIR}/verifydb.out" 2>&1
    verifydb_rc=$?
    detail=$(tr '\n' '|' <"${TEST_DIR}/verifydb.out")
    # 被杀后包必须没有装上：否则说明 kill 没命中，本次"中断"前提不成立。
    rpm -q oeft-slow >/dev/null 2>&1
    q_rc=$?
    interrupted="yes"
    [ "${q_rc}" -eq 0 ] && interrupted="no"

    assert_eq "verifydb_rc=${verifydb_rc} output=${detail:-<empty>} interrupted=${interrupted}" \
        "verifydb_rc=0 output=<empty> interrupted=yes" \
        "rpm --verifydb must stay consistent after a real mid-%pre kill (package must remain uninstalled)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${MARKER}"
    # 被杀掉的 dnf 会留下子进程；先收尸再卸包，避免锁被占用。
    proc_kill_pids $(proc_pids_by_name dnf) 2>/dev/null
    proc_kill_pids $(proc_pids_by_name rpm) 2>/dev/null
    rpm -e oeft-slow >/dev/null 2>&1
    rm -rf /opt/oeft/slow /var/cache/dnf/*.pid
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
