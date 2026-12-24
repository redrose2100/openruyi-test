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
# @Desc      :   File permission: no SUID file outside the baseline committed for this distro
# @TC        :   TC-SEC-FP-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_file_permission_12_suid_baseline"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if [ ! -f /etc/os-release ]; then
        LOG_ERROR "Precondition failed: /etc/os-release does not exist; cannot derive the SUID baseline name"
        exit 1
    fi
    . /etc/os-release
    if [ -z "${ID}" ] || [ -z "${VERSION_ID}" ]; then
        LOG_ERROR "Precondition failed: /etc/os-release has no ID or VERSION_ID; cannot derive the SUID baseline name"
        exit 1
    fi
    distro_id="${ID}-${VERSION_ID}"
    # 基线目录与用例脚本同级（8c93d6c3e 迁到 hardening/ 下），从脚本自身目录推导，
    # 以后再搬目录不会退回"找不到基线 ⇒ 恒红"。
    BASELINE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/baseline/suid-${distro_id}.txt"
    if [ ! -f "${BASELINE}" ]; then
        LOG_ERROR "no SUID baseline for distro ${distro_id}"
        exit 1
    fi

    timeout 50 find / -xdev -perm -4000 -type f 2>"${TEST_DIR}/find.err" | LC_ALL=C timeout 20 sort -u >"${TEST_DIR}/current.list"
    find_rc=${PIPESTATUS[0]}
    if [ "${find_rc}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: find / -xdev -perm -4000 failed (rc=${find_rc}): $(timeout 10 cat "${TEST_DIR}/find.err")"
        exit 1
    fi

    timeout 10 grep -v '^[[:space:]]*#' "${BASELINE}" | timeout 10 grep -v '^[[:space:]]*$' | LC_ALL=C timeout 20 sort -u >"${TEST_DIR}/baseline.list"
    timeout 20 comm -13 "${TEST_DIR}/baseline.list" "${TEST_DIR}/current.list" >"${TEST_DIR}/new.list"
    timeout 10 grep -Ec . "${TEST_DIR}/new.list" >"${TEST_DIR}/new.count"
    new_count=$(timeout 10 tr -d '[:space:]' <"${TEST_DIR}/new.count")

    printf 'object=SUID files outside baseline for distro %s\nexpected=0 new entries\nactual=%s new entries\n' \
        "${distro_id}" "${new_count}" >"${TEST_DIR}/evidence.log"
    printf 'baseline: %s\n' "${BASELINE}" >>"${TEST_DIR}/evidence.log"
    printf 'current SUID list:\n' >>"${TEST_DIR}/evidence.log"
    timeout 10 cat "${TEST_DIR}/current.list" >>"${TEST_DIR}/evidence.log"
    printf 'new entries:\n' >>"${TEST_DIR}/evidence.log"
    timeout 10 cat "${TEST_DIR}/new.list" >>"${TEST_DIR}/evidence.log"

    result=0
    if [ "${new_count}" -ne 0 ]; then
        result=1
    fi
    if [ "${result}" -ne 0 ]; then
        timeout 10 cat "${TEST_DIR}/evidence.log"
    fi
    CHECK_RESULT "${result}" 0 0 "object=SUID files outside the baseline for distro ${distro_id} expected 0 new actual ${new_count} new: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/new.list")" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
