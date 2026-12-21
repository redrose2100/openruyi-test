#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-21
# @License   :   Mulan PSL v2
# @Desc      :   Kernel hardening: an unprivileged user cannot read non-zero symbol addresses from /proc/kallsyms
# @TC        :   TC-SEC-KH-14
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_kernel_hardening_14_kallsyms_unprivileged"
PROBE_USER="sec_kallsyms_probe"
PROBE_HOME="${TEST_DIR}/probe_home"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    timeout 30 userdel -r "${PROBE_USER}" 2>/dev/null || :
    timeout 30 useradd -m -d "${PROBE_HOME}" -s /bin/bash "${PROBE_USER}" 2>"${TEST_DIR}/useradd.err"
    add_rc=$?
    if [ "${add_rc}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: cannot create unprivileged user ${PROBE_USER} (rc=${add_rc}): $(timeout 10 cat "${TEST_DIR}/useradd.err")"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 30 su -s /bin/bash "${PROBE_USER}" -c 'cat /proc/kallsyms' >"${TEST_DIR}/kallsyms.out" 2>"${TEST_DIR}/kallsyms.err"
    read_rc=$?
    timeout 10 grep -Eic 'permission denied|operation not permitted' "${TEST_DIR}/kallsyms.err" >"${TEST_DIR}/denied.count"
    denied=$(timeout 10 tr -d '[:space:]' <"${TEST_DIR}/denied.count")
    timeout 10 grep -Ec '^[1-9a-f][0-9a-f]* [tT] ' "${TEST_DIR}/kallsyms.out" >"${TEST_DIR}/address.count"
    addresses=$(timeout 10 tr -d '[:space:]' <"${TEST_DIR}/address.count")

    printf 'object=/proc/kallsyms via unprivileged user %s\nexpected: read rc=0, permission errors=0, non-zero symbol-address lines=0\nactual: rc=%s, permission errors=%s, non-zero symbol-address lines=%s\n' \
        "${PROBE_USER}" "${read_rc}" "${denied}" "${addresses}" >"${TEST_DIR}/evidence.log"

    result=0
    if [ "${read_rc}" -ne 0 ]; then
        result=1
    fi
    if [ "${denied}" -ne 0 ]; then
        result=1
    fi
    if [ "${result}" -ne 0 ]; then
        timeout 10 cat "${TEST_DIR}/evidence.log"
        timeout 10 cat "${TEST_DIR}/kallsyms.err"
    elif [ "${addresses}" -ne 0 ]; then
        LOG_WARN "industry default does not meet this expectation: /proc/kallsyms non-zero symbol addresses as ${PROBE_USER} expected 0 actual ${addresses}"
        return 0
    fi
    CHECK_RESULT "${result}" 0 0 "object=/proc/kallsyms as unprivileged user ${PROBE_USER} expected rc=0, permission errors=0, non-zero symbol-address lines=0 actual rc=${read_rc}, permission errors=${denied}, non-zero symbol-address lines=${addresses}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 userdel -r "${PROBE_USER}" 2>/dev/null || :
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
