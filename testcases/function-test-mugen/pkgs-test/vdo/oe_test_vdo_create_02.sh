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
# @Date      :   2023/09/20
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
    LOG_INFO "Start to run testcase:oe_test_vdo_create_02."
    vdo_dump=$(mktemp)
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --deduplication enabled >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --deduplication failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --deduplication did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --deduplication: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --emulate512 enabled >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --emulate512 failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --emulate512 did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --emulate512: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --force >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --force failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --force did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --force: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --indexMem 0.25 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --indexMem failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --indexMem did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --indexMem: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --maxDiscardSize 1G >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --maxDiscardSize failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --maxDiscardSize did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --maxDiscardSize: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --sparseIndex disabled >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --sparseIndex failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --sparseIndex did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --sparseIndex: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --vdoAckThreads 1 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --vdoAckThreads failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --vdoAckThreads did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --vdoAckThreads: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --vdoBioRotationInterval 64 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --vdoBioRotationInterval failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --vdoBioRotationInterval did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --vdoBioRotationInterval: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --vdoBioThreads 4 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --vdoBioThreads failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --vdoBioThreads did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --vdoBioThreads: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --vdoCpuThreads 2 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --vdoCpuThreads failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --vdoCpuThreads did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --vdoCpuThreads: my_vdo_volume not listed"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${vdo_dump}" || true
    clear_env
    LOG_INFO "End to restore the test environment."
}

main "$@"
