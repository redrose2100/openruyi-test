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
# @Desc   : storage A01: /etc lives on the root filesystem, not under /usr
# @TC     : TC-FT-STO-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_storage_01_etc_usr_separation"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd findmnt realpath
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    etc_target=$(findmnt -no TARGET /etc 2>/dev/null)
    etc_real=$(realpath /etc 2>/dev/null)
    usr_real=$(realpath /usr 2>/dev/null)
    under_usr="no"
    case "${etc_real}" in
    "${usr_real}"/*) under_usr="yes" ;;
    esac
    LOG_INFO "/etc target='${etc_target}' real='${etc_real}' /usr real='${usr_real}'"

    # A01：/etc 不能是 /usr 的子目录；配置与程序必须落在不同树里。
    assert_eq "etc_target=${etc_target:-<none>} etc_real=${etc_real:-<none>} under_usr=${under_usr}" \
        "etc_target=/ etc_real=/etc under_usr=no" \
        "/etc must be on the root filesystem and outside /usr (FHS A01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
