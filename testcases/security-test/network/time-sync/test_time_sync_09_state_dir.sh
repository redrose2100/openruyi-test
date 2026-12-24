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
# @Desc      :   Security test: chrony's state directory (/var/lib/chrony) is not accessible to other users
# @TC        :   TC-SEC-TSW2-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_time_sync_09_state_dir"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if ! tsw2_have_chrony; then
        install_rc=0
        (DNF_INSTALL "chrony") || install_rc=$?
        LOG_INFO "DNF_INSTALL chrony rc=${install_rc}"
    fi
    if ! tsw2_have_chrony; then
        LOG_ERROR "前置缺失: chrony 不在机器上; dnf list --available chrony 原文: $(timeout 120 dnf list --available chrony 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    state_dir=/var/lib/chrony
    meta=$(timeout 10 stat -c '%U %a' "${state_dir}" 2>/dev/null)
    owner=$(printf '%s' "${meta}" | awk '{print $1}')
    mode=$(printf '%s' "${meta}" | awk '{print $2}')
    LOG_INFO "${state_dir} owner=${owner:-?} mode=${mode:-?}"

    result=1
    if [ "${owner}" = "root" ] && [ $((0${mode} & 007)) -eq 0 ]; then
        result=0
    fi
    printf 'object=chrony-state-dir expected=root,no-o-access actual=%s:%s\n' \
        "${owner:-?}" "${mode:-?}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 ${state_dir} 属主 root 且其他用户无任何权限, 实测 ${owner:-?}:${mode:-?}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
