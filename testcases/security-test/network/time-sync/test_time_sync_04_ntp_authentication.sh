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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   Security test: every chrony time source is authenticated (symmetric key or NTS), never a bare unauthenticated server
# @TC        :   TC-SEC-TSW2-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_time_sync_04_auth"
CONF=/etc/chrony.conf

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if ! tsw2_have_chrony; then
        install_rc=0
        (DNF_INSTALL "chrony") || install_rc=$?
        LOG_INFO "DNF_INSTALL chrony rc=${install_rc}"
    fi
    if [ ! -f "${CONF}" ]; then
        LOG_ERROR "前置缺失: ${CONF} 不存在; dnf list --available chrony 原文: $(timeout 120 dnf list --available chrony 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    tsw2_chrony_servers "${CONF}" >"${TEST_DIR}/servers"
    total=$(grep -c . "${TEST_DIR}/servers" 2>/dev/null || true)
    unauth=""
    auth=""
    while IFS= read -r line; do
        [ -n "${line}" ] || continue
        if printf '%s\n' "${line}" | awk '{for (i=2;i<=NF;i++) if ($i=="key" || $i ~ /^nts/) exit 0; exit 1}'; then
            auth="${auth}${line}|"
        else
            unauth="${unauth}${line}|"
        fi
    done <"${TEST_DIR}/servers"
    LOG_INFO "时间源 ${total} 条, 已认证 ${auth:+yes}, 未认证: ${unauth:-<none>}"

    result=1
    if [ "${total}" -ge 1 ] && [ -z "${unauth}" ]; then
        result=0
    fi
    printf 'object=ntp-source-authentication expected=all-key|nts actual_total=%s unauth=%s\n' \
        "${total}" "${unauth:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望每条 chrony server/pool 都带 key 或 nts 认证, 实测 ${total} 条中未认证: '${unauth:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
