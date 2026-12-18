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
# @Desc      :   Smoke test: make builds a trivial target when it is packaged
# @TC        :   TC-SMOKE-RUNTIME-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_runtime_make_optional"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    if ! command -v make >/dev/null 2>&1; then
        LOG_INFO "[skip-optional] make not packaged"
        exit 0
    fi
    rm -rf "${TEST_DIR}/project"
    mkdir -p "${TEST_DIR}/project"
    cat >"${TEST_DIR}/project/Makefile" <<'MAKEFILE'
all: result.txt

result.txt:
	printf 'make built\n' > result.txt

clean:
	rm -f result.txt
MAKEFILE
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    make -C "${TEST_DIR}/project" >"${TEST_DIR}/make.log" 2>&1
    make_rc=$?
    rebuilt_rc=1
    if [ -f "${TEST_DIR}/project/result.txt" ]; then
        make -C "${TEST_DIR}/project" >>"${TEST_DIR}/make.log" 2>&1
        rebuilt_rc=$?
    fi
    content=$(cat "${TEST_DIR}/project/result.txt" 2>/dev/null)
    up_to_date=$(grep -c 'up to date' "${TEST_DIR}/make.log")

    test "${make_rc}" -eq 0 && test "${rebuilt_rc}" -eq 0 && test "${content}" = "make built" && test "${up_to_date}" -ge 1
    CHECK_RESULT $? 0 0 "make 应构建 result.txt 且第二次执行报告 up to date, 实际: make_rc=${make_rc} rebuilt_rc=${rebuilt_rc} content='${content}' up_to_date=${up_to_date} log='$(cat "${TEST_DIR}/make.log" | tr '\n' '|')'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
