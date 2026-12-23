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
# @Desc      :   Security test: /tmp and /var/tmp are mounted with at least nosuid
# @TC        :   TC-SEC-DP-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_dataprotect_05_tmp_mount_options"

# 判据（生效挂载选项）：
#   `/tmp` 与 `/var/tmp` 各自解析到的挂载点（可能是根分区）的 options 必须含 `nosuid`。
# 设计口径是"noexec/nosuid/nodev 至少 nosuid"：noexec 与 nodev 只记录，不参与判定，
# 因为发行版允许 /tmp 可执行（部分构建流程依赖）。两处都带 nosuid 才通过。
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

function run_test() {
    LOG_INFO "Start to run test."

    tmp_line=$(mount_options_of /tmp)
    vartmp_line=$(mount_options_of /var/tmp)
    LOG_INFO "/tmp -> '${tmp_line}'; /var/tmp -> '${vartmp_line}'"
    LOG_INFO "sticky 位: /tmp $(timeout 10 stat -c '%a %U:%G' /tmp 2>&1 | tr '\n' '|'); /var/tmp $(timeout 10 stat -c '%a %U:%G' /var/tmp 2>&1 | tr '\n' '|')"

    tmp_opts=$(printf '%s' "${tmp_line}" | cut -d' ' -f2-)
    vartmp_opts=$(printf '%s' "${vartmp_line}" | cut -d' ' -f2-)
    tmp_nosuid=0
    vartmp_nosuid=0
    case ",${tmp_opts}," in
        *",nosuid,"*) tmp_nosuid=1 ;;
    esac
    case ",${vartmp_opts}," in
        *",nosuid,"*) vartmp_nosuid=1 ;;
    esac

    if [ "${tmp_nosuid}" -eq 0 ]; then
        LOG_ERROR "/tmp 缺少 nosuid: 解析到 '${tmp_line}' (期望 options 含 nosuid); 全部挂载明细: $(timeout 20 findmnt -no TARGET,OPTIONS 2>/dev/null | grep -E ' /tmp( |$)' | tr '\n' '|')"
    fi
    if [ "${vartmp_nosuid}" -eq 0 ]; then
        LOG_ERROR "/var/tmp 缺少 nosuid: 解析到 '${vartmp_line}' (期望 options 含 nosuid); 全部挂载明细: $(timeout 20 findmnt -no TARGET,OPTIONS 2>/dev/null | grep -E ' /var/tmp( |$)' | tr '\n' '|')"
    fi

    [ "${tmp_nosuid}" -eq 1 ] && [ "${vartmp_nosuid}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=/tmp 与 /var/tmp 挂载选项 expected 都含 nosuid actual /tmp='${tmp_line}' /var/tmp='${vartmp_line}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
