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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: an auditd logrotate drop-in exists, covers /var/log/audit, and parses with logrotate -d
# @TC        :   TC-SEC-AI-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180

TEST_DIR="/tmp/sec_audit_integrity_07_logrotate_config"
ROTATE_DIR="/etc/logrotate.d"

# 判定三步，缺一不可：
#   1) /etc/logrotate.d 下存在 auditd 相关的 drop-in；
#   2) 该 drop-in 覆盖 /var/log/audit（否则审计日志永不轮转，最终把盘写满后
#      审计自己先死）；
#   3) `logrotate -d` 能解析这份配置（语法错了等于没有配置）——-d 是 dry-run，
#      不旋转任何文件，不改动现有日志。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cmdline=$(timeout 10 tr -d '\000' < /proc/cmdline 2>/dev/null)
    if ! command -v logrotate >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: logrotate 不存在 (期望 logrotate 包提供, 实测 command -v logrotate 为空); rpm -q --whatprovides logrotate: $(timeout 30 rpm -q --whatprovides logrotate 2>&1 | tr '\n' ' ' | head -c 200); cmdline: ${cmdline}"
        exit 1
    fi

    : >"${TEST_DIR}/config.list"
    for conf in "${ROTATE_DIR}"/auditd*; do
        [ -f "${conf}" ] || continue
        printf '%s\n' "${conf}" >>"${TEST_DIR}/config.list"
    done
    conf_count=$(grep -c . "${TEST_DIR}/config.list")
    LOG_INFO "${ROTATE_DIR} 下 auditd 配置 ${conf_count} 份: $(tr '\n' ' ' <"${TEST_DIR}/config.list"); ${ROTATE_DIR} 全部内容: $(ls -1 "${ROTATE_DIR}" 2>&1 | tr '\n' ' ' | head -c 400)"

    verdict=1
    if [ "${conf_count}" -eq 0 ]; then
        verdict=0
        LOG_ERROR "缺少 audit 日志轮转配置: ${ROTATE_DIR}/auditd* 一个都没有 (期望 audit 包提供 logrotate drop-in, 实测 0 份); cmdline: ${cmdline}"
    else
        while IFS= read -r conf; do
            [ -n "${conf}" ] || continue
            if grep -qF '/var/log/audit' "${conf}"; then
                LOG_INFO "${conf} 覆盖 /var/log/audit"
            else
                verdict=0
                LOG_ERROR "${conf} 未覆盖 /var/log/audit (期望包含该路径, 实测 $(head -n 5 "${conf}" | tr '\n' '|' | head -c 300))"
            fi
            timeout 60 logrotate -d "${conf}" >"${TEST_DIR}/logrotate-d.out" 2>&1
            rotate_rc=$?
            if [ "${rotate_rc}" -ne 0 ] || grep -qiE '^error' "${TEST_DIR}/logrotate-d.out"; then
                verdict=0
                LOG_ERROR "${conf} 解析失败: logrotate -d rc=${rotate_rc}; 输出: $(grep -iE 'error|reading' "${TEST_DIR}/logrotate-d.out" | head -n 6 | tr '\n' '|' | head -c 500)"
            else
                LOG_INFO "${conf} logrotate -d 解析通过 (rc=0)"
            fi
        done <"${TEST_DIR}/config.list"
    fi

    [ "${verdict}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=${ROTATE_DIR}/auditd* expected 至少 1 份 drop-in, 覆盖 /var/log/audit 且 logrotate -d 解析通过 actual conf_count=${conf_count} verdict=${verdict}; 清单: $(tr '\n' ' ' <"${TEST_DIR}/config.list")" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
