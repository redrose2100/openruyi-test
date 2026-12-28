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
# @Desc      :   Smoke test: an unlinked file disappears from the namespace but stays open
# @TC        :   TC-SMOKE-FS-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_unlink_invisible"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/dir"
    printf 'still-readable\n' >"${TEST_DIR}/dir/target.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    exec 3<"${TEST_DIR}/dir/target.txt"
    open_rc=$?
    rm -f "${TEST_DIR}/dir/target.txt"
    rm_rc=$?
    namespace_gone=1
    test -e "${TEST_DIR}/dir/target.txt" || namespace_gone=0
    listed=$(ls -1 "${TEST_DIR}/dir" 2>/dev/null | grep -cxF 'target.txt')
    content=""
    if [ "${open_rc}" -eq 0 ]; then
        read -r content <&3
    fi
    exec 3<&-

    test "${open_rc}" -eq 0 && test "${rm_rc}" -eq 0 && test "${namespace_gone}" -eq 0 && test "${listed}" -eq 0 && test "${content}" = "still-readable"
    CHECK_RESULT $? 0 0 "unlink 后文件应从命名空间消失但已打开描述符仍可读, 实际: open_rc=${open_rc} rm_rc=${rm_rc} namespace_exists=$(test -e "${TEST_DIR}/dir/target.txt" && echo yes || echo no) listed=${listed} content='${content}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    exec 3<&- 2>/dev/null
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
