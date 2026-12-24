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
# @Desc      :   File permission: /etc/crontab delivered by crontabs is mode 0644
# @TC        :   TC-SEC-FP-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_file_permission_08_crontab_mode"
CRON_PACKAGES="cronie crontabs"
TARGET_PATH="/etc/crontab"
# /etc/crontab 由 crontabs 交付，上游默认 0644（原断言 0600 是自己加严）。
EXPECTED_MODE="0644"
EXPECTED_MODE_NUM=$((8#0644))

# 装包失败判红：证据带 dnf 原始输出与 dnf list --available 原文。
function cron_install_red() {
    local reason=$1 install_log=$2 install_rc=$3
    local install_raw list_out list_rc
    install_raw=$(timeout 10 cat "${install_log}" 2>&1)
    list_out=$(timeout 120 dnf list --available ${CRON_PACKAGES} 2>&1)
    list_rc=$?
    LOG_ERROR "Precondition failed: ${reason}; DNF_INSTALL rc=${install_rc}; dnf stderr/stdout: $(printf '%s' "${install_raw}" | tr '\n' '|'); dnf list --available ${CRON_PACKAGES} rc=${list_rc}: $(printf '%s' "${list_out}" | tr '\n' '|')"
    exit 1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    # DNF_INSTALL 失败时退出码随实现不同（python 变体 255 / shell 变体 1），
    # 子 shell 把 rc 留在 install_rc 里，由本用例一律判红，绝不让"包/配置缺失"变成跳过。
    install_log="${TEST_DIR}/dnf-install.log"
    (DNF_INSTALL "${CRON_PACKAGES}") >"${install_log}" 2>&1
    install_rc=$?
    if [ "${install_rc}" -ne 0 ]; then
        cron_install_red "DNF_INSTALL ${CRON_PACKAGES} failed" "${install_log}" "${install_rc}"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # /etc/crontab 必须存在且 stat 成功；失败即判红，保留 stat 的 stderr 原文。
    # mode/owner 一律走 stat -c '%a %U:%G'，不解析 ls -ld 的符号位/时区列。
    stat_out=$(timeout 10 stat -c '%a %U:%G' "${TARGET_PATH}" 2>&1)
    stat_rc=$?
    if [ "${stat_rc}" -ne 0 ] || [ -z "${stat_out}" ]; then
        LOG_ERROR "Precondition failed: cannot stat ${TARGET_PATH} rc=${stat_rc} stat_out='${stat_out}'; DNF_INSTALL ${CRON_PACKAGES} rc=${install_rc}"
        exit 1
    fi
    mode=${stat_out%% *}
    file_owner=${stat_out#* }

    # 期望值冻结在上游默认 0644：实测只记录成 first_measurement，脚本永不自适应。
    LOG_INFO "first_measurement=${mode} owner=${file_owner} expected=${EXPECTED_MODE}"
    case "${mode}" in
        ''|*[!0-7]*) LOG_ERROR "unparsable mode '${mode}' object='${TARGET_PATH}' mode='${mode}' stat_raw='${stat_out}'"; exit 1 ;;
    esac
    mode_num=$((8#${mode}))
    printf 'object=%s expected=%s actual=%s owner=%s first_measurement=%s\n' "${TARGET_PATH}" "${EXPECTED_MODE}" "${mode}" "${file_owner}" "${mode}" >"${TEST_DIR}/evidence.log"
    [ "${mode_num}" -eq "${EXPECTED_MODE_NUM}" ]
    result=$?
    if [ "${result}" -ne 0 ]; then
        timeout 10 cat "${TEST_DIR}/evidence.log"
    fi
    CHECK_RESULT "${result}" 0 0 "object=${TARGET_PATH} expected mode ${EXPECTED_MODE} actual mode ${mode} owner ${file_owner}; first_measurement=${mode}; note=expectation frozen at upstream default, do not auto-adjust" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
