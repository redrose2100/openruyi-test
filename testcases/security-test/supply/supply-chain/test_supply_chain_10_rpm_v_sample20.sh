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
# @Desc      :   Security test: 20 equally sampled packages pass rpm -V without checksum/missing anomalies
# @TC        :   TC-SEC-SC-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_supply_chain_10_rpm_v_sample"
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
    LOG_INFO "取样规则: rpm -qa --qf '%{NAME}' | sort -u 后等距取 (NR-1)%step==0 (step = ${total}/20 向下取整), 共 $(wc -l <"${SAMPLE}") 个: $(tr '\n' ' ' <"${SAMPLE}")"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    checksum=""
    missing=""
    errors=""
    other=""
    scanned=0
    while read -r name; do
        [ -n "${name}" ] || continue
        scanned=$((scanned + 1))
        timeout 120 rpm -V "${name}" >"${TEST_DIR}/${name}.out" 2>&1
        rc=$?
        if [ "${rc}" -gt 1 ]; then
            errors="${errors}${name}(rc=${rc}) "
            continue
        fi
        hit5=$(grep -E '^[SM5DLUGTP?.]*5[SM5DLUGTP?.]*[[:space:]]' "${TEST_DIR}/${name}.out" | head -n 3)
        hitmiss=$(grep -E '^missing[[:space:]]' "${TEST_DIR}/${name}.out" | head -n 3)
        hitother=$(grep -E '^[SM5DLUGTP?.]+[[:space:]]' "${TEST_DIR}/${name}.out" | head -n 3)
        [ -n "${hit5}" ] && checksum="${checksum}${name}:${hit5} "
        [ -n "${hitmiss}" ] && missing="${missing}${name}:${hitmiss} "
        if [ -z "${hit5}" ] && [ -z "${hitmiss}" ] && [ -n "${hitother}" ]; then
            other="${other}${name}:${hitother} "
        fi
    done <"${SAMPLE}"
    LOG_INFO "rpm -V 抽样 ${scanned} 个包: checksum '${checksum:-无}' missing '${missing:-无}' 其它属性 '${other:-无}' 执行失败 '${errors:-无}'"

    result=1
    detail="存在 checksum/missing 异常"
    if [ "${scanned}" -ne 20 ]; then
        detail="抽样数不是 20 (实测 ${scanned}), 结论不成立"
    elif [ -n "${errors}" ]; then
        detail="rpm -V 执行失败: ${errors}"
    elif [ -z "${checksum}" ] && [ -z "${missing}" ]; then
        result=0
        detail="抽样包无 checksum 不符、无文件缺失"
    fi

    echo "object=rpm-V(sample=${scanned}) expected=no-missing-no-checksum actual-checksum='${checksum}' actual-missing='${missing}'" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "抽样 ${scanned} 个包 rpm -V 期望无 checksum 不符且无 missing, 实测 checksum '${checksum:-无}' missing '${missing:-无}' 其它 '${other:-无}' 执行失败 '${errors:-无}', 判定='${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
