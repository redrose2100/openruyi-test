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
# @Desc      :   Security test: the default TLS cipher set contains no suite below TLS 1.2
# @TC        :   TC-SEC-CP-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-policy/crypto_policy_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_policy_02_tls_floor"

# 判据：`openssl ciphers -v` 的生效集合（本机 openssl 默认策略下真实可用的套件）。
# 第 2 列是该套件声明的最低协议版本；出现 SSLv3/TLSv1/TLSv1.1 说明默认集合仍然
#  advertise 低于 TLS1.2 的能力（crypto policy 生效时这一列只剩 TLSv1.2/1.3）。
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    cp_require_openssl
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dump_rc=0
    cp_dump_ciphers "${TEST_DIR}/ciphers.txt" || dump_rc=$?
    total=$(wc -l <"${TEST_DIR}/ciphers.txt" 2>/dev/null || echo 0)
    histogram=$(cp_protocol_histogram "${TEST_DIR}/ciphers.txt")
    weakest=$(cp_weakest_protocol "${TEST_DIR}/ciphers.txt")
    weak_rank=${weakest%% *}
    weak_proto=${weakest#* }
    cp_weak_suites "${TEST_DIR}/ciphers.txt" >"${TEST_DIR}/weak.txt"
    weak_count=$(wc -l <"${TEST_DIR}/weak.txt")
    strong_count=$(awk '$2 == "TLSv1.2" || $2 == "TLSv1.3"' "${TEST_DIR}/ciphers.txt" | wc -l)
    LOG_INFO "生效套件数=${total}, 协议分布=${histogram}, 最弱协议=${weak_proto}(rank=${weak_rank}), 低于 TLS1.2 的套件数=${weak_count}, TLS1.2+ 套件数=${strong_count}"

    result=1
    detail="结论不成立"
    if [ "${dump_rc}" -ne 0 ] || [ "${total}" -eq 0 ]; then
        detail="取不到生效套件集合 (openssl ciphers -v rc=${dump_rc}, 条目=${total})"
    elif [ "${weak_rank}" -eq 0 ]; then
        detail="生效集合的协议列无法解析 (最弱协议='${weak_proto}')"
    elif [ "${weak_count}" -gt 0 ]; then
        detail="生效集合里仍有 ${weak_count} 个低于 TLS1.2 的套件 (最弱协议 ${weak_proto}), 前 5 条: $(head -n 5 "${TEST_DIR}/weak.txt" | tr '\n' '|')"
    elif [ "${strong_count}" -eq 0 ]; then
        detail="生效集合里没有 TLS1.2/TLS1.3 套件，openssl 实际上不可用"
    else
        result=0
        detail="生效集合最低协议为 TLS1.2，无低于 TLS1.2 的套件"
    fi

    echo "object=default-tls-floor expected=min-protocol>=TLS1.2 actual-weakest=${weak_proto} actual-weak-count=${weak_count} histogram='${histogram}' detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 openssl 默认生效套件集合里没有低于 TLS1.2 的套件, 实测最弱协议=${weak_proto}(rank=${weak_rank}) 低于 TLS1.2 的套件数=${weak_count} TLS1.2+ 套件数=${strong_count} 协议分布=${histogram}, 判定='${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
