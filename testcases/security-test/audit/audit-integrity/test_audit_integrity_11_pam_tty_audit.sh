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
# @Desc      :   Security test: pam_tty_audit status is determinable and consistent, i.e. any reference in /etc/pam.d resolves to a real module
# @TC        :   TC-SEC-AI-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120

TEST_DIR="/tmp/sec_audit_integrity_11_pam_tty_audit"
PAM_DIR="/etc/pam.d"

# 本检查点要求"启用状态可判定并记录"：未在任何 pam.d 服务里引用 pam_tty_audit
# 时按"未配置"记录，不算红（是否强制 TTY 审计属站点策略）。
# 但"引用了却加载不了"必须判红，否则配置是一张空头支票：
#   * 引用行必须能在 /usr/lib64/security 或 /lib64/security 找到 pam_tty_audit.so；
#   * pam.d 目录本身必须非空（空目录说明 PAM 能力缺失，不是"未配置"）。

function find_module() {
    local candidate
    for candidate in /usr/lib64/security/pam_tty_audit.so /lib64/security/pam_tty_audit.so \
        /usr/lib/security/pam_tty_audit.so /lib/security/pam_tty_audit.so; do
        if [ -e "${candidate}" ]; then
            printf '%s' "${candidate}"
            return 0
        fi
    done
    return 1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cmdline=$(timeout 10 tr -d '\000' < /proc/cmdline 2>/dev/null)
    if [ ! -d "${PAM_DIR}" ]; then
        LOG_ERROR "前置缺失: ${PAM_DIR} 不存在 (期望 PAM 配置目录存在, 实测不存在); cmdline: ${cmdline}"
        exit 1
    fi
    pam_files=$(ls -1 "${PAM_DIR}" 2>/dev/null | wc -l)
    if [ "${pam_files}" -eq 0 ]; then
        LOG_ERROR "前置缺失: ${PAM_DIR} 为空 (期望至少 system-auth/password-auth 等配置, 实测 0 个文件); cmdline: ${cmdline}"
        exit 1
    fi

    : >"${TEST_DIR}/refs.list"
    timeout 30 grep -l 'pam_tty_audit' "${PAM_DIR}"/* 2>/dev/null >>"${TEST_DIR}/refs.list"
    ref_count=$(grep -c . "${TEST_DIR}/refs.list")

    module_path=""
    module_present=0
    if module_path=$(find_module); then
        module_present=1
    fi

    if [ "${ref_count}" -eq 0 ]; then
        status="not-configured"
        LOG_INFO "pam_tty_audit 未在 ${PAM_DIR} 任何服务里引用, 按未配置记录 (不算红); 模块文件: ${module_path:-<missing>}; ${PAM_DIR} 文件数 ${pam_files}"
    else
        status="configured"
        LOG_INFO "pam_tty_audit 引用 ${ref_count} 个 pam.d 文件: $(tr '\n' ' ' <"${TEST_DIR}/refs.list")"$'\n'"$(timeout 20 grep -h 'pam_tty_audit' $(tr '\n' ' ' <"${TEST_DIR}/refs.list") 2>/dev/null | head -n 10)"
    fi

    verdict=1
    if [ "${ref_count}" -gt 0 ] && [ "${module_present}" -eq 0 ]; then
        verdict=0
        LOG_ERROR "pam_tty_audit 被引用但模块文件找不到: $(tr '\n' ' ' <"${TEST_DIR}/refs.list") 引用了 pam_tty_audit, 但 /usr/lib64/security 与 /lib64/security 下都没有 pam_tty_audit.so; rpm -q --whatprovides pam_tty_audit.so: $(timeout 30 rpm -q --whatprovides pam_tty_audit.so 2>&1 | tr '\n' ' ' | head -c 300)"
    fi

    [ "${verdict}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=pam_tty_audit 状态 expected 可判定: 未引用记未配置(不红), 引用则模块必须存在 actual status=${status} ref_count=${ref_count} module='${module_path:-<missing>}'; cmdline: ${cmdline}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
