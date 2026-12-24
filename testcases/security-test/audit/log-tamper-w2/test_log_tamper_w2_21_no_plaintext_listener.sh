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
# @Desc      :   Security test: no plaintext syslog listener is open on port 514/tcp or 514/udp
# @TC        :   TC-SEC-LTW2-21
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_log_tamper_w2_21_plaintext"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if ! command -v ss >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "iproute") || install_rc=$?
        LOG_INFO "DNF_INSTALL iproute rc=${install_rc}"
    fi
    if ! command -v ss >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: ss 不可用; dnf list --available iproute 原文: $(timeout 120 dnf list --available iproute 2>&1 | tr '\n' ' ' | head -c 300)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 30 ss -lntu >"${TEST_DIR}/listeners" 2>"${TEST_DIR}/ss.err"
    lines=$(awk 'NR>1 && NF>0' "${TEST_DIR}/listeners" | wc -l)
    plain=""
    while read -r _net _state _recv _send laddr _rest; do
        [ -n "${laddr}" ] || continue
        port=${laddr##*:}
        case "${port}" in
            514) plain="${plain}${laddr} " ;;
        esac
    done < <(awk 'NR>1' "${TEST_DIR}/listeners")
    LOG_INFO "监听项 ${lines} 个; 514 明文监听: ${plain:-<none>}"

    result=1
    if [ "${lines}" -ge 1 ] && [ -z "${plain}" ]; then
        result=0
    fi
    printf 'object=plaintext-syslog-listener expected=none-on-514 actual_listeners=%s plain=%s\n' \
        "${lines}" "${plain:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望没有本地明文 syslog 监听 (tcp/udp 514), 实测监听项 ${lines} 个, 514 监听: '${plain:-<none>}'; stderr: $(tr '\n' '|' <"${TEST_DIR}/ss.err" | head -c 200)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
