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
# @Desc      :   Smoke test: rpm -ql lists installed files that exist on disk
# @TC        :   TC-SMOKE-PKG-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_pkg_rpm_list_files"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpm -ql bash >"${TEST_DIR}/files.log" 2>"${TEST_DIR}/files.err"
    list_rc=$?
    file_count=$(grep -c '^/' "${TEST_DIR}/files.log")
    bash_path=$(grep -x '/usr/bin/bash\|/bin/bash' "${TEST_DIR}/files.log" | head -n 1)
    absent=0
    while IFS= read -r path; do
        case "${path}" in
            /usr/share/doc* | /usr/share/man* | /usr/share/info*) continue ;;
        esac
        test -e "${path}" || absent=$((absent + 1))
    done <"${TEST_DIR}/files.log"

    test "${list_rc}" -eq 0 && test "${file_count}" -ge 5 && test -n "${bash_path}" && test -x "${bash_path}" && test "${absent}" -eq 0
    CHECK_RESULT $? 0 0 "rpm -ql bash 应列出不少于 5 个文件且可执行文件存在、无缺失条目, 实际: rc=${list_rc} files=${file_count} bash='${bash_path}' absent=${absent} stderr='$(cat "${TEST_DIR}/files.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
