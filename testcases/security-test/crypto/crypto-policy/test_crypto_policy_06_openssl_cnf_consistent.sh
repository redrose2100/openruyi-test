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
# @Desc      :   Security test: openssl.cnf MinProtocol does not relax the system crypto policy floor
# @TC        :   TC-SEC-CP-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-policy/crypto_policy_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_policy_06_openssl_cnf"

# 判据分两侧，都是"生效值/声明值"而不是纯文本：
#   policy 侧：`update-crypto-policies --show` 的取值 → 映射成该 policy 的 TLS 下限；
#   openssl 侧：`openssl ciphers -v` 的生效集合推出最弱协议，
#               以及 openssl.cnf 里若显式写了 MinProtocol，它的声明值必须不低于 policy 下限。
# 两侧任一低于 policy 下限就是冲突（配置把 policy 放松了）。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    cp_require_openssl
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # rc 单独接：cp_policy_show 不往 stdout 打东西，`$(... || true)` 会拿到空串。
    show_rc=0
    cp_policy_show "${TEST_DIR}/show.txt" || show_rc=$?
    policy=$(tr -d '[:space:]' <"${TEST_DIR}/show.txt" 2>/dev/null | head -c 100)
    policy_rank=0
    if [ "${show_rc}" -eq 0 ] && [ -n "${policy}" ]; then
        policy_rank=$(cp_policy_floor_rank "${policy}")
    fi
    if [ "${policy_rank}" -eq 0 ]; then
        # 机制缺失或 policy 名无法识别：按 DISTRO 默认策略 DEFAULT 的下限（TLS1.2）比较，
        # 并把"取了默认口径"写进日志和失败消息，避免看起来像拿到了真实 policy。
        policy_rank=4
        LOG_WARN "crypto policy 取值不可用 (show rc=${show_rc}, policy='${policy}')，按 DEFAULT 口径 TLS1.2 比较"
        policy_source="default-fallback(TLSv1.2)"
    else
        policy_source="update-crypto-policies --show='${policy}'"
    fi
    LOG_INFO "policy 侧: ${policy_source} → 下限 rank=${policy_rank}"

    cp_dump_ciphers "${TEST_DIR}/ciphers.txt"
    weakest=$(cp_weakest_protocol "${TEST_DIR}/ciphers.txt")
    effective_rank=${weakest%% *}
    effective_proto=${weakest#* }
    LOG_INFO "openssl 生效集合最弱协议=${effective_proto}(rank=${effective_rank}), 分布=$(cp_protocol_histogram "${TEST_DIR}/ciphers.txt")"

    explicit_value=""
    explicit_rank=0
    explicit_src=""
    for cnf in /etc/pki/tls/openssl.cnf "$(cp_openssldir)/openssl.cnf"; do
        [ -r "${cnf}" ] || continue
        val=$(timeout 30 sed -n 's/^[[:space:]]*MinProtocol[[:space:]]*=[[:space:]]*\([^[:space:]#]*\).*$/\1/p' "${cnf}" 2>/dev/null | tail -n 1)
        if [ -n "${val}" ]; then
            explicit_value="${val}"
            explicit_src="${cnf}"
            explicit_rank=$(cp_proto_rank "${val}")
        fi
        LOG_INFO "检查 ${cnf}: MinProtocol='${val:-<未设置>}'"
    done
    if [ -n "${explicit_value}" ]; then
        LOG_INFO "openssl.cnf 显式 MinProtocol='${explicit_value}' (来源 ${explicit_src}, rank=${explicit_rank})"
    else
        LOG_INFO "openssl.cnf 未显式设置 MinProtocol（不构成『声明比 policy 松』的冲突）"
    fi

    result=1
    detail="结论不成立"
    if [ "${effective_rank}" -eq 0 ]; then
        detail="openssl 生效集合为空或协议列无法解析 (最弱协议='${effective_proto}')"
    elif [ -n "${explicit_value}" ] && [ "${explicit_rank}" -eq 0 ]; then
        detail="MinProtocol='${explicit_value}' 无法识别为协议版本"
    elif [ -n "${explicit_value}" ] && [ "${explicit_rank}" -lt "${policy_rank}" ]; then
        detail="冲突: openssl.cnf 声明 MinProtocol='${explicit_value}'(rank=${explicit_rank}) 低于 policy 下限 rank=${policy_rank} (${policy_source})"
    elif [ "${effective_rank}" -lt "${policy_rank}" ]; then
        detail="冲突: openssl 生效下限 ${effective_proto}(rank=${effective_rank}) 低于 policy 下限 rank=${policy_rank} (${policy_source})"
    else
        result=0
        detail="policy 下限 rank=${policy_rank}, openssl 生效下限 ${effective_proto}(rank=${effective_rank}), 显式 MinProtocol='${explicit_value:-未设置}' → 不冲突"
    fi

    echo "object=openssl-cnf-vs-policy expected=no-relaxation actual-policy='${policy}' actual-policy-rank=${policy_rank} actual-effective='${effective_proto}' actual-effective-rank=${effective_rank} actual-explicit='${explicit_value}' detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 openssl.cnf 与 crypto policy 不冲突 (声明值与生效下限都不低于 policy 下限): policy 侧 ${policy_source} rank=${policy_rank}, openssl 生效下限 ${effective_proto}(rank=${effective_rank}), 显式 MinProtocol='${explicit_value:-未设置}', 判定='${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
