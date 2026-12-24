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
# @Desc      :   Security test: the rsyslog spool directory exists and is accessible only to root
# @TC        :   TC-SEC-LTW2-18
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=150
TEST_DIR="/tmp/sec_log_tamper_w2_18_rsyslog_spool"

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
        LOG_ERROR "前置缺失: rsyslog 不在机器上; dnf list --available rsyslog 原文: $(timeout 120 dnf list --available rsyslog 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    spool=/var/spool/rsyslog
    verdict=$(ltw2_perm_verdict "${spool}" root "" 077)
    LOG_INFO "spool=${spool} verdict=${verdict}"

    result=1
    [ "${verdict}" = "ok" ] && result=0
    printf 'object=rsyslog-spool-permissions expected=root,no-g/o-access actual=%s\n' \
        "${verdict}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 ${spool} 存在且属主 root、组/其他无任何权限, 实测 '${verdict}'; rsyslog 包文件: $(timeout 30 rpm -ql rsyslog 2>/dev/null | grep -i spool | tr '\n' ' ' | head -c 200)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
