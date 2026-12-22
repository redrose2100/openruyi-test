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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: rpm -qi exposes the mandatory metadata fields
# @TC        :   TC-SMOKE-PKG-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_pkg_rpm_info"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpm -qi bash >"${TEST_DIR}/info.log" 2>"${TEST_DIR}/info.err"
    info_rc=$?
    fields=0
    for key in Name Version Release Architecture License; do
        value=$(awk -v key="${key}" '$0 ~ "^" key " *:" {sub("^" key " *: *", ""); print; exit}' "${TEST_DIR}/info.log")
        test -n "${value}" && fields=$((fields + 1))
    done
    epoch_line=$(grep -c '^Epoch' "${TEST_DIR}/info.log")

    test "${info_rc}" -eq 0 && test "${fields}" -eq 5 && test "${epoch_line}" -le 1
    CHECK_RESULT $? 0 0 "rpm -qi bash 应给出 5 个非空元数据字段, 实际: rc=${info_rc} fields=${fields}/5 output='$(head -n 6 "${TEST_DIR}/info.log" | tr '\n' '|')' stderr='$(cat "${TEST_DIR}/info.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
