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
    LOG_INFO "Start to run testcase:oe_test_create_03."
    vdo_dump=$(mktemp)
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --vdoHashZoneThreads 1 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --vdoHashZoneThreads failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --vdoHashZoneThreads did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --vdoHashZoneThreads: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --vdoLogicalSize 128M >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --vdoLogicalSize failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --vdoLogicalSize did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --vdoLogicalSize: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --vdoLogicalThreads 1 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --vdoLogicalThreads failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --vdoLogicalThreads did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --vdoLogicalThreads: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --vdoLogLevel info >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --vdoLogLevel failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --vdoLogLevel did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --vdoLogLevel: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --vdoPhysicalThreads 1 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --vdoPhysicalThreads failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --vdoPhysicalThreads did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --vdoPhysicalThreads: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --vdoSlabSize 128M >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --vdoSlabSize failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --vdoSlabSize did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --vdoSlabSize: my_vdo_volume not listed"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${vdo_dump}" || true
    clear_env
    LOG_INFO "End to restore the test environment."
}

main "$@"
