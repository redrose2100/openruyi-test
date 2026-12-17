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
    touch /var/log/vdo_create.log
    LOG_INFO "End to prepare the test environment"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run testcase:oe_test_vdo_create_01."
    vdo_dump=$(mktemp)

    vdo create --help | grep "usage: vdo create"
    CHECK_RESULT $? 0 0 "Check vdo create --help failed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create -n failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create -n did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create -n: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --verbose >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --verbose failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --verbose did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --verbose: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 -f /etc/vdoconf.yml >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create -f failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create -f did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create -f: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --logfile /var/log/vdo_create.log >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --logfile failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --logfile did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --logfile: my_vdo_volume not listed"
    sudo rm /var/log/vdo_create.log

    if vdo create -h | grep "writePolicy"; then
        vdo create -n my_vdo_volume --device /dev/loop0 --writePolicy auto >"${vdo_dump}" 2>&1; vdo_rc=$?
        CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --writePolicy failed"
        grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
        if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
        CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --writePolicy did not print Creating"
        # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
        vdo list | grep -qw "my_vdo_volume"
        CHECK_RESULT $? 0 0 "Check vdo create --writePolicy: my_vdo_volume not listed"
        vdo remove -n my_vdo_volume
    fi

    vdo create -n my_vdo_volume --device /dev/loop0 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --device failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --device did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --device: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --activate enabled >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --activate failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --activate did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --activate: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --blockMapCacheSize 128M >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --blockMapCacheSize failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --blockMapCacheSize did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --blockMapCacheSize: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    vdo create -n my_vdo_volume --device /dev/loop0 --compression enabled >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo create --compression failed"
    grep -q "Creating" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo create --compression did not print Creating"
    # 此断言禁止再串管道（| tail / | head 会让 $? 变成管尾命令的 rc）
    vdo list | grep -qw "my_vdo_volume"
    CHECK_RESULT $? 0 0 "Check vdo create --compression: my_vdo_volume not listed"
    vdo remove -n my_vdo_volume

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${vdo_dump}" || true
    clear_env
    LOG_INFO "End to restore the test environment."
}

main "$@"
