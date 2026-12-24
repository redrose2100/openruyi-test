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
# @Desc      :   Security test: the system CA bundle is root-owned and not writable by group/world
# @TC        :   TC-SEC-TSW2-14
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_time_sync_14_ca_perms"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bundle=$(tsw2_ca_bundle)
    if [ -z "${bundle}" ]; then
        LOG_ERROR "前置缺失: 找不到非空的系统 CA 包 (/etc/pki/tls/certs/ca-bundle.crt 或 /etc/ssl/certs/ca-certificates.crt)"
        exit 1
    fi
    meta=$(timeout 10 stat -c '%U %G %a' "${bundle}" 2>/dev/null)
    owner=$(printf '%s' "${meta}" | awk '{print $1}')
    group=$(printf '%s' "${meta}" | awk '{print $2}')
    mode=$(printf '%s' "${meta}" | awk '{print $3}')
    LOG_INFO "${bundle} ${owner:-?}:${group:-?}:${mode:-?}"

    result=1
    if [ "${owner}" = "root" ] && [ "${group}" = "root" ] && [ $((0${mode} & 022)) -eq 0 ]; then
        result=0
    fi
    printf 'object=ca-bundle-permissions expected=root:root,no-gw-ow actual=%s:%s:%s\n' \
        "${owner:-?}" "${group:-?}" "${mode:-?}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 ${bundle} 属主 root:root 且组/其他不可写, 实测 ${owner:-?}:${group:-?}:${mode:-?}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
