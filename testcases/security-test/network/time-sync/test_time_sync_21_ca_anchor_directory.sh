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
# @Desc      :   Security test: the CA trust anchor drop-in directory exists and is not writable by unprivileged users
# @TC        :   TC-SEC-TSW2-21
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_time_sync_21_anchors"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dir=""
    for candidate in /etc/pki/ca-trust/source/anchors /etc/pki/ca-trust/source /etc/ssl/certs; do
        if [ -d "${candidate}" ]; then
            dir="${candidate}"
            break
        fi
    done
    if [ -z "${dir}" ]; then
        LOG_ERROR "前置缺失: 找不到 CA 信任锚目录 (/etc/pki/ca-trust/source/anchors 等)"
        exit 1
    fi
    meta=$(timeout 10 stat -c '%U %a' "${dir}" 2>/dev/null)
    owner=$(printf '%s' "${meta}" | awk '{print $1}')
    mode=$(printf '%s' "${meta}" | awk '{print $2}')
    anchors=$(find "${dir}" -maxdepth 1 -type f 2>/dev/null | wc -l)
    LOG_INFO "anchor dir=${dir} owner=${owner:-?} mode=${mode:-?} files=${anchors}"

    result=1
    if [ "${owner}" = "root" ] && [ $((0${mode} & 002)) -eq 0 ]; then
        result=0
    fi
    printf 'object=ca-anchor-directory expected=root,no-world-write actual_dir=%s mode=%s files=%s\n' \
        "${dir}" "${mode:-?}" "${anchors}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 CA 信任锚目录 ${dir} 属主 root 且其他用户不可写, 实测 ${owner:-?}:${mode:-?} (含 ${anchors} 个文件)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
