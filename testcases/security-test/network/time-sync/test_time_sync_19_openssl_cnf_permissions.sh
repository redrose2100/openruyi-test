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
# @Desc      :   Security test: the system openssl configuration is root-owned and not writable by group/world
# @TC        :   TC-SEC-TSW2-19
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_time_sync_19_openssl_cnf"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    found=0
    bad=""
    detail=""
    for f in /etc/pki/tls/openssl.cnf /etc/ssl/openssl.cnf; do
        [ -f "${f}" ] || continue
        found=$((found + 1))
        meta=$(timeout 10 stat -c '%U %G %a' "${f}" 2>/dev/null)
        owner=$(printf '%s' "${meta}" | awk '{print $1}')
        group=$(printf '%s' "${meta}" | awk '{print $2}')
        mode=$(printf '%s' "${meta}" | awk '{print $3}')
        detail="${detail}${f}=${owner:-?}:${group:-?}:${mode:-?} "
        if [ "${owner}" != "root" ] || [ "${group}" != "root" ] || [ $((0${mode} & 022)) -ne 0 ]; then
            bad="${bad}${f}=${owner:-?}:${group:-?}:${mode:-?} "
        fi
    done
    LOG_INFO "openssl 配置: ${detail:-<none>}; 不合规: ${bad:-<none>}"

    result=1
    if [ "${found}" -ge 1 ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=openssl-config-permissions expected=root:root,no-gw-ow actual_found=%s bad=%s\n' \
        "${found}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望系统 openssl.cnf 属主 root:root 且组/其他不可写, 实测 ${found} 份中不合规: '${bad:-<none>}', 明细 '${detail:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
