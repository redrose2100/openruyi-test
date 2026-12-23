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
# @Desc      :   Security test: 20 sampled packages carry non-empty VENDOR/BUILDHOST with one consistent vendor
# @TC        :   TC-SEC-SC-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_supply_chain_13_provenance"
ALL_PKGS="${TEST_DIR}/all-names.txt"
SAMPLE="${TEST_DIR}/sample-20.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    supply_require_rpm
    timeout 60 rpm -qa --qf '%{NAME}\n' | sort -u >"${ALL_PKGS}"
    total=$(wc -l <"${ALL_PKGS}")
    if [ "${total}" -lt 20 ]; then
        LOG_ERROR "前置校验失败: rpmdb 包数不足 20 (期望 >=20, 实测 ${total})"
        exit 1
    fi
    supply_sample_to_file 20 "${ALL_PKGS}" "${SAMPLE}"
    LOG_INFO "取样规则: rpm -qa --qf '%{NAME}' | sort -u 后等距取 (NR-1)%step==0 (step = ${total}/20 向下取整), 共 20 个"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    empty=""
    vendor_list="${TEST_DIR}/vendors.txt"
    host_list="${TEST_DIR}/buildhosts.txt"
    : >"${vendor_list}"
    : >"${host_list}"
    scanned=0
    while read -r pkg; do
        [ -n "${pkg}" ] || continue
        scanned=$((scanned + 1))
        line=$(timeout 30 rpm -q --qf '%{VENDOR}|%{BUILDHOST}\n' "${pkg}" 2>/dev/null | head -n 1)
        vendor=${line%%|*}
        buildhost=${line#*|}
        if [ -z "${vendor}" ] || [ "${vendor}" = "(none)" ] ||
            [ -z "${buildhost}" ] || [ "${buildhost}" = "(none)" ]; then
            empty="${empty}${pkg}(vendor='${vendor}' buildhost='${buildhost}') "
            continue
        fi
        printf '%s\n' "${vendor}" >>"${vendor_list}"
        printf '%s\n' "${buildhost}" >>"${host_list}"
    done <"${SAMPLE}"

    vendors=$(sort -u "${vendor_list}" | tr '\n' ' ')
    vendor_count=$(sort -u "${vendor_list}" | wc -l)
    host_count=$(sort -u "${host_list}" | wc -l)
    LOG_INFO "抽样 ${scanned} 个包: vendor 去重 ${vendor_count} 个 [${vendors}], buildhost 去重 ${host_count} 个, 空字段/缺省 ${empty:-无}"
    if [ "${host_count}" -gt 1 ]; then
        LOG_WARN "构建主机不一致（允许, 但需记录）: $(sort -u "${host_list}" | tr '\n' ' ')"
    fi

    result=1
    detail=""
    if [ "${scanned}" -ne 20 ]; then
        detail="抽样数不是 20 (实测 ${scanned}), 结论不成立"
    elif [ -n "${empty}" ]; then
        detail="存在 VENDOR/BUILDHOST 为空或 (none) 的包: ${empty}"
    elif [ "${vendor_count}" -ne 1 ]; then
        detail="VENDOR 不唯一: ${vendors}"
    else
        result=0
        detail="VENDOR 一致(${vendors}), BUILDHOST 非空(${host_count} 个构建主机)"
    fi

    echo "object=build-provenance(sample=${scanned}) expected=non-empty-and-consistent actual-vendors='${vendors}' buildhosts=${host_count} empty='${empty}'" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望抽样 ${scanned} 个包的 VENDOR/BUILDHOST 非空且 VENDOR 一致, 实测判定='${detail}', 构建主机: $(sort -u "${host_list}" | tr '\n' ' ' | head -c 300)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
