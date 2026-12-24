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
# @Desc      :   Security test: IMA is measuring at runtime and the runtime measurement list is non-empty
# @TC        :   TC-SEC-BCW2-16
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_boot_chain_w2_16_ima_runtime"
MEASURE="/sys/kernel/security/ima/runtime_measurements"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if [ ! -d /sys/kernel/security/ima ]; then
        LOG_ERROR "IMA 运行期接口不存在: /sys/kernel/security/ima 缺失 (securityfs 未挂载或内核未启用 IMA); mounts: $(grep -w securityfs /proc/mounts | tr '\n' ' ' | head -c 200)"
        exit 1
    fi
    if [ ! -r "${MEASURE}" ]; then
        LOG_ERROR "前置缺失: ${MEASURE} 不可读 (期望 IMA 测量列表可读, 实测不可读); /sys/kernel/security/ima 内容: $(ls /sys/kernel/security/ima 2>&1 | tr '\n' ' ' | head -c 300)"
        exit 1
    fi
    timeout 30 cat "${MEASURE}" >"${TEST_DIR}/measurements" 2>"${TEST_DIR}/read.err"
    count=$(grep -c . "${TEST_DIR}/measurements" 2>/dev/null || true)
    sample=$(head -n 2 "${TEST_DIR}/measurements" | tr '\n' '|' | head -c 300)
    LOG_INFO "IMA 运行期测量条目 ${count} 条; 样例: ${sample}"

    result=1
    if [ "${count}" -ge 1 ]; then
        result=0
    fi
    printf 'object=ima-runtime-measurement expected=count>=1 actual=%s\n' "${count}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 IMA 运行期测量列表非空 (至少 1 条), 实测 ${count} 条; 接口=${MEASURE}; 样例=${sample:-<none>}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
