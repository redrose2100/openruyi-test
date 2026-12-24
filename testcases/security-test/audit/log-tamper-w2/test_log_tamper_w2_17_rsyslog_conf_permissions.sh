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
# @Desc      :   Security test: rsyslog configuration is root-owned and not writable by group/world
# @TC        :   TC-SEC-LTW2-17
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=150
TEST_DIR="/tmp/sec_log_tamper_w2_17_rsyslog_conf"
FILES="${TEST_DIR}/conf.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if ! timeout 30 rpm -q --whatprovides rsyslog >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "rsyslog") || install_rc=$?
        LOG_INFO "DNF_INSTALL rsyslog rc=${install_rc}"
    fi
    if ! timeout 30 rpm -q --whatprovides rsyslog >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: rsyslog 不在机器上 (期望安装后校验配置权限); dnf list --available rsyslog 原文: $(timeout 120 dnf list --available rsyslog 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    {
        [ -f /etc/rsyslog.conf ] && printf '%s\n' /etc/rsyslog.conf
        find /etc/rsyslog.d -maxdepth 1 -type f -name '*.conf' 2>/dev/null
    } | sort -u >"${FILES}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    total=$(grep -c . "${FILES}" 2>/dev/null || true)
    bad=""
    detail=""
    while IFS= read -r f; do
        [ -n "${f}" ] || continue
        verdict=$(ltw2_perm_verdict "${f}" root "" 022)
        detail="${detail}${f}=${verdict} "
        [ "${verdict}" = "ok" ] || bad="${bad}${f}=${verdict} "
    done <"${FILES}"
    LOG_INFO "rsyslog 配置明细: ${detail:-<none>}; 不合规: ${bad:-<none>}"

    result=1
    if [ "${total}" -ge 1 ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=rsyslog-config-permissions expected=root-owned,no-gw-ow actual_total=%s bad=%s\n' \
        "${total}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 rsyslog 主配置与 rsyslog.d/*.conf 属主 root 且组/其他不可写, 实测 ${total} 个文件中不合规: '${bad:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
