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
# @Desc      :   Security test: btmp/wtmp/lastlog have safe permissions (btmp not readable by others, none world-writable)
# @TC        :   TC-SEC-LTW2-19
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_log_tamper_w2_19_login_logs"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bad=""
    detail=""
    seen=0
    # 每个文件单独给禁止位掩码：btmp 记录失败登录，任何其他用户不可读；wtmp/lastlog 只要求其他用户不可写。
    for spec in "/var/log/btmp:077" "/var/log/wtmp:002" "/var/log/lastlog:002"; do
        f=${spec%%:*}
        forbid=${spec#*:}
        if [ ! -e "${f}" ]; then
            bad="${bad}${f}=<missing> "
            continue
        fi
        seen=$((seen + 1))
        verdict=$(ltw2_perm_verdict "${f}" root "" "${forbid}")
        detail="${detail}${f}=${verdict} "
        [ "${verdict}" = "ok" ] || bad="${bad}${f}=${verdict} "
    done
    LOG_INFO "登录日志明细: ${detail:-<none>}; 不合规: ${bad:-<none>}"

    result=1
    if [ "${seen}" -ge 1 ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=login-log-permissions expected=btmp-0600,wtmp/lastlog-no-world-write actual_seen=%s bad=%s\n' \
        "${seen}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 /var/log/btmp 属主 root 且其他用户无权限, wtmp/lastlog 其他用户不可写, 实测不合规: '${bad:-<none>}', 明细 '${detail:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
