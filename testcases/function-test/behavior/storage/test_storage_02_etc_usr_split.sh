#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : storage A01: a service package ships config in /etc and the binary in /usr
# @TC     : TC-FT-STO-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_storage_02_etc_usr_split"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    # openssh-server 是本发行版的基线服务包，缺包判红（不是环境跳过）。
    require_pkg openssh-server
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpm -ql openssh-server >"${TEST_DIR}/files.list" 2>&1
    list_rc=$?
    etc_files=$(grep -c '^/etc/' "${TEST_DIR}/files.list")
    sshd_path=$(grep -E '^/usr/(s?bin)/sshd$' "${TEST_DIR}/files.list" | head -n 1)
    etc_state="missing"
    [ "${etc_files}" -gt 0 ] && etc_state="present"
    sshd_state="missing"
    [ -n "${sshd_path}" ] && sshd_state="present"
    LOG_INFO "rpm -ql rc=${list_rc} etc_files=${etc_files} sshd='${sshd_path:-<none>}'"

    # 断言对象是"打包布局"：配置项落在 /etc，可执行文件落在 /usr。
    assert_eq "list=${list_rc} etc=${etc_state} sshd=${sshd_state}" \
        "list=0 etc=present sshd=present" \
        "openssh-server must place config under /etc and sshd under /usr (FHS A01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
