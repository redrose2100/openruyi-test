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
# @Desc      :   Security test: the chrony key file holding NTP shared secrets is root-only (0600)
# @TC        :   TC-SEC-TSW2-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_time_sync_05_keyfile"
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

    keyfile=$(awk '/^[[:space:]]*keyfile[[:space:]]/ {print $2; exit}' "${CONF}" 2>/dev/null)
    [ -n "${keyfile}" ] || keyfile=/etc/chrony.keys
    symmetric=$(tsw2_chrony_servers "${CONF}" | awk '{for (i=2;i<=NF;i++) if ($i=="key") {print; exit}}')
    LOG_INFO "keyfile='${keyfile}' 存在=$([ -f "${keyfile}" ] && echo yes || echo no); 使用对称密钥=$([ -n "${symmetric}" ] && echo yes || echo no)"

    nts=$(tsw2_chrony_servers "${CONF}" | grep -c 'nts' || true)
    result=1
    expected="keyfile root:0600 (or NTS-only deployment)"
    if [ -n "${symmetric}" ] && [ ! -f "${keyfile}" ]; then
        # 配了对称密钥却没有 key 文件 = 认证配置不完整，判红而不是"文件不存在所以跳过"。
        state="symmetric-without-keyfile"
        actual="missing (server line: ${symmetric})"
    elif [ ! -f "${keyfile}" ]; then
        # NTS-only 部署没有 key 文件是正常的；但必须确有 NTS 源。
        if [ "${nts}" -ge 1 ]; then
            result=0
            state="nts-only"
        else
            state="no-keyfile-no-nts"
        fi
        actual="absent, nts_sources=${nts}"
    else
        meta=$(timeout 10 stat -c '%U %a' "${keyfile}" 2>/dev/null)
        owner=$(printf '%s' "${meta}" | awk '{print $1}')
        mode=$(printf '%s' "${meta}" | awk '{print $2}')
        state="keyfile-present"
        actual="${owner:-?}:${mode:-?}"
        if [ "${owner}" = "root" ] && [ "${mode}" = "600" ]; then
            result=0
        fi
    fi
    LOG_INFO "keyfile='${keyfile}' state=${state} actual='${actual}'"
    printf 'object=chrony-keyfile expected=%s actual_state=%s actual=%s\n' \
        "${expected}" "${state}" "${actual}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 ${keyfile} 为 root:0600 或纯 NTS 部署, 实测 state='${state}' actual='${actual}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
