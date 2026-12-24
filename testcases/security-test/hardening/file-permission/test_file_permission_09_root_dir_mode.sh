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
# @Desc      :   File permission: /root is not writable by other and is owned by root:root
# @TC        :   TC-SEC-FP-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_file_permission_09_root_dir_mode"
TARGET_PATH="/root"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if [ ! -e "${TARGET_PATH}" ]; then
        LOG_ERROR "Precondition failed: ${TARGET_PATH} does not exist; expected a root-owned directory not writable by other"
        exit 1
    fi

    mode=$(timeout 10 stat -c '%a' "${TARGET_PATH}" 2>"${TEST_DIR}/stat.err")
    stat_rc=$?
    if [ "${stat_rc}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: cannot stat ${TARGET_PATH} (rc=${stat_rc}): $(timeout 10 cat "${TEST_DIR}/stat.err")"
        exit 1
    fi
    owner=$(timeout 10 stat -c '%u:%g' "${TARGET_PATH}" 2>>"${TEST_DIR}/stat.err")
    owner_rc=$?
    if [ "${owner_rc}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: cannot read the owner of ${TARGET_PATH} (rc=${owner_rc}): $(timeout 10 cat "${TEST_DIR}/stat.err")"
        exit 1
    fi

    LOG_INFO "actual /root mode ${mode}"
    case "${mode}" in
        ''|*[!0-7]*) LOG_ERROR "unparsable mode '${mode}' object='${TARGET_PATH}' stat_raw='${mode}'"; exit 1 ;;
    esac
    mode_num=$((8#${mode}))
    other_write=$(( mode_num & 8#0002 ))
    printf 'object=%s expected=not writable by other and owned by root:root actual mode=%s owner=%s other-write-bit=%s\n' \
        "${TARGET_PATH}" "${mode}" "${owner}" "${other_write}" >"${TEST_DIR}/evidence.log"

    result=0
    if [ "${other_write}" -ne 0 ]; then
        result=1
    fi
    if [ "${owner}" != "0:0" ]; then
        result=1
    fi
    if [ "${result}" -ne 0 ]; then
        timeout 10 cat "${TEST_DIR}/evidence.log"
    fi
    CHECK_RESULT "${result}" 0 0 "object=${TARGET_PATH} expected not writable by other (mode & 0002 == 0) and owned by root:root (0:0) actual mode ${mode} owner ${owner}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
