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
# @Desc      :   File permission: /etc/ssh/sshd_config is mode 0600
# @TC        :   TC-SEC-FP-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_file_permission_06_sshd_config_mode"
TARGET_PATH="/etc/ssh/sshd_config"
EXPECTED_MODE="0600"
EXPECTED_MODE_NUM=$((8#0600))

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 20 rpm -q --whatprovides openssh-server >"${TEST_DIR}/whatprovides.out" 2>"${TEST_DIR}/whatprovides.err"
    provide_rc=$?
    if [ "${provide_rc}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: no installed package provides openssh-server (rc=${provide_rc}): $(timeout 10 cat "${TEST_DIR}/whatprovides.out" "${TEST_DIR}/whatprovides.err")"
        exit 1
    fi

    if [ ! -e "${TARGET_PATH}" ]; then
        LOG_ERROR "Precondition failed: ${TARGET_PATH} does not exist; expected mode ${EXPECTED_MODE}"
        exit 1
    fi

    mode=$(timeout 10 stat -c '%a' "${TARGET_PATH}" 2>"${TEST_DIR}/stat.err")
    stat_rc=$?
    if [ "${stat_rc}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: cannot stat ${TARGET_PATH} (rc=${stat_rc}): $(timeout 10 cat "${TEST_DIR}/stat.err")"
        exit 1
    fi

    case "${mode}" in
        ''|*[!0-7]*) LOG_ERROR "unparsable mode '${mode}' object='${TARGET_PATH}' stat_raw='${mode}'"; exit 1 ;;
    esac
    mode_num=$((8#${mode}))
    printf 'object=%s expected=%s actual=%s\n' "${TARGET_PATH}" "${EXPECTED_MODE}" "${mode}" >"${TEST_DIR}/evidence.log"
    [ "${mode_num}" -eq "${EXPECTED_MODE_NUM}" ]
    result=$?
    if [ "${result}" -ne 0 ]; then
        timeout 10 cat "${TEST_DIR}/evidence.log"
    fi
    CHECK_RESULT "${result}" 0 0 "object=${TARGET_PATH} expected mode ${EXPECTED_MODE} actual mode ${mode}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
