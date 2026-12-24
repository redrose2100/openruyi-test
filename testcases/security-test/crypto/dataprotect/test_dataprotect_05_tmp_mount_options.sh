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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: /tmp is mounted nosuid; a separate /var/tmp must be nosuid,nodev
# @TC        :   TC-SEC-DP-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_dataprotect_05_tmp_mount_options"

# 判据（生效挂载选项）：
#   A `/tmp` 解析到的挂载点 options 必须含 `nosuid`（保持原有判定，判红）；
#   B `/var/tmp` 先判是否独立挂载（target 精确等于 /var/tmp）：
#     独立 → options 必须同时含 `nosuid,nodev`，缺一判红；
#     未独立 → evidence: var-tmp=on-root，不判红（随根分区口径，根分区另有用例）。
#   `/var/tmp` 不存在属于前置缺失，判红，不落到第三种状态。
# 解析到的挂载点与选项一并打印：没独立挂载时会直接看到根分区的选项。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function mount_options_of() {
    timeout 20 findmnt -no TARGET,OPTIONS -T "$1" 2>/dev/null | head -n 1
}

# 独立挂载判定：findmnt 取 target，失败再按 /proc/mounts 的 target 精确匹配。
function mount_target_of() {
    local target findmnt_rc
    target=$(timeout 20 findmnt -n -o TARGET -T "$1" 2>/dev/null)
    findmnt_rc=$?
    target=$(printf '%s\n' "${target}" | head -n 1)
    if [ "${findmnt_rc}" -ne 0 ] || [ -z "${target}" ]; then
        target=$(timeout 10 awk -v p="$1" '$2 == p { print $2; exit }' /proc/mounts 2>/dev/null)
    fi
    printf '%s' "${target}"
}

function run_test() {
    LOG_INFO "Start to run test."

    tmp_line=$(mount_options_of /tmp)
    vartmp_line=$(mount_options_of /var/tmp)
    vartmp_target=$(mount_target_of /var/tmp)
    LOG_INFO "/tmp -> '${tmp_line}'; /var/tmp -> target='${vartmp_target}' '${vartmp_line}'"
    LOG_INFO "sticky 位: /tmp $(timeout 10 stat -c '%a %U:%G' /tmp 2>&1 | tr '\n' '|'); /var/tmp $(timeout 10 stat -c '%a %U:%G' /var/tmp 2>&1 | tr '\n' '|')"

    tmp_opts=$(printf '%s' "${tmp_line}" | cut -d' ' -f2-)
    vartmp_opts=$(printf '%s' "${vartmp_line}" | cut -d' ' -f2-)
    tmp_nosuid=0
    vartmp_nosuid=0
    vartmp_nodev=0
    case ",${tmp_opts}," in
        *",nosuid,"*) tmp_nosuid=1 ;;
    esac
    case ",${vartmp_opts}," in
        *",nosuid,"*) vartmp_nosuid=1 ;;
    esac
    case ",${vartmp_opts}," in
        *",nodev,"*) vartmp_nodev=1 ;;
    esac

    if [ "${tmp_nosuid}" -eq 0 ]; then
        LOG_ERROR "/tmp 缺少 nosuid: 解析到 '${tmp_line}' (期望 options 含 nosuid); 全部挂载明细: $(timeout 20 findmnt -no TARGET,OPTIONS 2>/dev/null | grep -E ' /tmp( |$)' | tr '\n' '|')"
    fi

    vartmp_separate=0
    [ "${vartmp_target}" = "/var/tmp" ] && vartmp_separate=1
    vartmp_ok=0
    if [ ! -d /var/tmp ]; then
        LOG_ERROR "前置缺失: /var/tmp 不存在 (期望目录存在; 实测 $(timeout 10 ls -ld /var/tmp 2>&1 | tr '\n' '|')); /proc/mounts 中 /var/tmp: $(timeout 10 awk '$2 == "/var/tmp"' /proc/mounts 2>&1 | tr '\n' '|')"
    elif [ "${vartmp_separate}" -eq 1 ]; then
        if [ "${vartmp_nosuid}" -eq 1 ] && [ "${vartmp_nodev}" -eq 1 ]; then
            vartmp_ok=1
        else
            LOG_ERROR "/var/tmp 独立挂载缺少 nosuid/nodev: 解析到 '${vartmp_line}' (期望 options 同时含 nosuid 与 nodev, 实测 nosuid=${vartmp_nosuid} nodev=${vartmp_nodev}); 全部挂载明细: $(timeout 20 findmnt -no TARGET,OPTIONS 2>/dev/null | grep -E ' /var/tmp( |$)' | tr '\n' '|')"
        fi
    else
        LOG_INFO "evidence: var-tmp=on-root"
        vartmp_ok=1
    fi

    [ "${tmp_nosuid}" -eq 1 ] && [ "${vartmp_ok}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=/tmp 与 /var/tmp 挂载选项 expected /tmp 含 nosuid; /var/tmp 独立时同时含 nosuid,nodev actual /tmp='${tmp_line}' /var/tmp target='${vartmp_target}' '${vartmp_line}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
