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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: dnf makecache succeeds, proving repo metadata is fetchable
# @TC        :   TC-SMOKE-PKG-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/smoke_pkg_makecache"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y makecache >"${TEST_DIR}/makecache.log" 2>&1
    makecache_rc=$?
    meta_expired=$(grep -c 'Metadata cache created' "${TEST_DIR}/makecache.log")
    repolist=$(dnf repolist --quiet 2>/dev/null | grep -c '^[a-zA-Z]')

    test "${makecache_rc}" -eq 0
    CHECK_RESULT $? 0 0 "dnf makecache 应成功(元数据可取), 实际: rc=${makecache_rc} cache_created_hits=${meta_expired} repos=${repolist} output='$(tail -10 "${TEST_DIR}/makecache.log" | tr '\n' '|')'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
