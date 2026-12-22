#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-21
# @License   :   Mulan PSL v2
# @Desc      :   File permission: the system directories hold no world-writable regular files
# @TC        :   TC-SEC-FP-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_file_permission_11_no_world_writable"
SYSTEM_DIRS="/etc /usr/bin /usr/sbin /bin /sbin /usr/lib /lib64"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    : >"${TEST_DIR}/hits"
    : >"${TEST_DIR}/find.err"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    find_rc=0
    missing=""
    for one_dir in ${SYSTEM_DIRS}; do
        if [ ! -d "${one_dir}" ]; then
            missing="${missing} ${one_dir}"
            continue
        fi
        timeout 20 find "${one_dir}/" -xdev -type f -perm -0002 >>"${TEST_DIR}/hits" 2>>"${TEST_DIR}/find.err" || find_rc=1
    done

    timeout 10 grep -Ec . "${TEST_DIR}/hits" >"${TEST_DIR}/hit.count"
    hits=$(timeout 10 tr -d '[:space:]' <"${TEST_DIR}/hit.count")
    printf 'object=world-writable regular files under:%s\nexpected=0\nactual=%s\nmissing dirs:%s\n' \
        "${SYSTEM_DIRS}" "${hits}" "${missing:- none}" >"${TEST_DIR}/evidence.log"
    timeout 10 cat "${TEST_DIR}/hits" >>"${TEST_DIR}/evidence.log"

    result=0
    if [ "${find_rc}" -ne 0 ]; then
        result=1
    fi
    if [ "${hits}" -ne 0 ]; then
        result=1
    fi
    if [ "${result}" -ne 0 ]; then
        timeout 10 cat "${TEST_DIR}/evidence.log"
        timeout 10 cat "${TEST_DIR}/find.err"
    fi
    CHECK_RESULT "${result}" 0 0 "object=world-writable regular files under ${SYSTEM_DIRS} expected 0 actual ${hits} (find rc=${find_rc})" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
