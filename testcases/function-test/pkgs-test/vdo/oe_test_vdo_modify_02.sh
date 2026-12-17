#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   cuikeyu
# @Contact   :   cky2536184321@163.com
# @Date      :   2023/09/21
# @License   :   Mulan PSL v2
# @Desc      :   Test vdo
# #############################################
# shellcheck disable=SC1091
source "common/common_vdo.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    deploy_env
    LOG_INFO "End to prepare the test environment"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run testcase:oe_test_vdo_modify_02."
    vdo_dump=$(mktemp)

    vdo modify -n my_vdo_volume --vdoBioRotationInterval 128 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --vdoBioRotationInterval failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --vdoBioRotationInterval did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Bio rotation interval:[[:space:]]*128([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --vdoBioRotationInterval: 128 not visible in vdo status"

    vdo modify -n my_vdo_volume --vdoBioThreads 4 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --vdoBioThreads failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --vdoBioThreads did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Bio submission threads:[[:space:]]*4([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --vdoBioThreads: 4 not visible in vdo status"

    vdo modify -n my_vdo_volume --vdoCpuThreads 4 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --vdoCpuThreads failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --vdoCpuThreads did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'CPU-work threads:[[:space:]]*4([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --vdoCpuThreads: 4 not visible in vdo status"

    vdo modify -n my_vdo_volume --vdoHashZoneThreads 2 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --vdoHashZoneThreads failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --vdoHashZoneThreads did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Hash zone threads:[[:space:]]*2([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --vdoHashZoneThreads: 2 not visible in vdo status"

    vdo modify -n my_vdo_volume --vdoLogicalThreads 2 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --vdoLogicalThreads failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --vdoLogicalThreads did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Logical thread count:[[:space:]]*2([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --vdoLogicalThreads: 2 not visible in vdo status"

    vdo modify -n my_vdo_volume --vdoPhysicalThreads 2 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --vdoPhysicalThreads failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --vdoPhysicalThreads did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Physical thread count:[[:space:]]*2([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --vdoPhysicalThreads: 2 not visible in vdo status"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${vdo_dump}" || true
    clear_env
    LOG_INFO "End to restore the test environment."
}

main "$@"
