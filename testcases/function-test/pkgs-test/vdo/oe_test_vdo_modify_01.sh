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
    touch /var/log/vdo_modify.log
    LOG_INFO "End to prepare the test environment"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run testcase:oe_test_vdo_modify_01."
    vdo_dump=$(mktemp)

    vdo modify --help | grep "usage: vdo modify"
    CHECK_RESULT $? 0 0 "Check vdo modify --help failed"

    vdo modify -a --blockMapCacheSize 256M >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify -a failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify -a did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Block map cache size:[[:space:]]*(256M|268435456)([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify -a: blockMapCacheSize 256M not visible in vdo status"

    vdo modify -n my_vdo_volume --blockMapCacheSize 256M >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify -n failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify -n did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Block map cache size:[[:space:]]*(256M|268435456)([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify -n: blockMapCacheSize 256M not visible in vdo status"

    vdo modify -n my_vdo_volume --blockMapCacheSize 256M -f /etc/vdoconf.yml >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify -f failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify -f did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Block map cache size:[[:space:]]*(256M|268435456)([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify -f: blockMapCacheSize 256M not visible in vdo status"

    vdo modify -n my_vdo_volume --blockMapCacheSize 256M --logfile /var/log/vdo_modify.log >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --logfile <pathname> failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --logfile did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Block map cache size:[[:space:]]*(256M|268435456)([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --logfile: blockMapCacheSize 256M not visible in vdo status"

    vdo modify --verbose -n my_vdo_volume --blockMapCacheSize 256M >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --verbose failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --verbose did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Block map cache size:[[:space:]]*(256M|268435456)([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --verbose: blockMapCacheSize 256M not visible in vdo status"

    vdo modify -n my_vdo_volume --blockMapCacheSize 256M >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --blockMapCacheSize failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --blockMapCacheSize did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Block map cache size:[[:space:]]*(256M|268435456)([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --blockMapCacheSize: 256M not visible in vdo status"

    vdo modify -n my_vdo_volume --blockMapPeriod 200 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --blockMapPeriod failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --blockMapPeriod did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Block map period:[[:space:]]*200([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --blockMapPeriod: 200 not visible in vdo status"

    vdo modify -n my_vdo_volume --maxDiscardSize 8K >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --maxDiscardSize failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --maxDiscardSize did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Maximum discard size:[[:space:]]*(8K|8192)([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --maxDiscardSize: 8K not visible in vdo status"

    vdo modify -n my_vdo_volume --vdoAckThreads 2 >"${vdo_dump}" 2>&1; vdo_rc=$?
    CHECK_RESULT "${vdo_rc}" 0 0 "Check vdo modify --vdoAckThreads failed"
    grep -q "Changes" "${vdo_dump}"; vdo_grep_rc=$?
    if [ "${vdo_rc}" -ne 0 ] || [ "${vdo_grep_rc}" -ne 0 ]; then tail -c 20000 "${vdo_dump}"; fi
    CHECK_RESULT "${vdo_grep_rc}" 0 0 "Check vdo modify --vdoAckThreads did not print Changes"
    vdo status --name my_vdo_volume | grep -Eq 'Acknowledgement threads:[[:space:]]*2([[:space:]]|$)'
    CHECK_RESULT $? 0 0 "Check vdo modify --vdoAckThreads: 2 not visible in vdo status"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${vdo_dump}" || true
    sudo rm /var/log/vdo_modify.log
    clear_env
    LOG_INFO "End to restore the test environment."
}

main "$@"
