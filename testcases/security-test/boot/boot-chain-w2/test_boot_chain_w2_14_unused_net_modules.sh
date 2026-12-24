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
# @Desc      :   Security test: uncommon network protocols (dccp/sctp/rds/tipc) are neither loaded nor registered, shrinking the remote attack surface
# @TC        :   TC-SEC-BCW2-14
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_boot_chain_w2_14_unused_net"
PROTO_LIST="dccp sctp rds tipc"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 10 cat /proc/net/protocols >"${TEST_DIR}/protocols" 2>"${TEST_DIR}/proto.err"
    proto_lines=$(grep -c . "${TEST_DIR}/protocols" 2>/dev/null || true)
    loaded=$(bcw2_loaded_modules | tr '\n' ' ')
    bad=""
    for proto in ${PROTO_LIST}; do
        if grep -qw "${proto}" "${TEST_DIR}/protocols"; then
            bad="${bad}${proto}(registered) "
        elif printf '%s\n' "${loaded}" | grep -qw "${proto}"; then
            bad="${bad}${proto}(loaded) "
        fi
    done
    # 正对照：TCP/UDP 必须在协议表里，否则说明读取口径失效。
    controls=""
    for proto in tcp udp; do
        grep -qw "${proto}" "${TEST_DIR}/protocols" && controls="${controls}${proto} "
    done
    LOG_INFO "协议表 ${proto_lines} 行, 对照 '${controls:-<none>}', 异常协议: ${bad:-<none>}"

    result=1
    if [ "${proto_lines}" -ge 1 ] && [ -n "${controls}" ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=unused-network-protocols expected=none-of-dccp/sctp/rds/tipc actual_bad=%s controls=%s\n' \
        "${bad:-none}" "${controls:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 dccp/sctp/rds/tipc 既未注册也未加载, 实测异常: '${bad:-<none>}'; 对照 TCP/UDP: '${controls:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
