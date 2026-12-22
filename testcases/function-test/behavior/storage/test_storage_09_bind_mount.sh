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
# @Desc   : storage: a bind mount exposes the source tree at the target path
# @TC     : TC-FT-STO-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_storage_09_bind_mount"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mount umount findmnt
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/src" "${TEST_DIR}/dst"
    printf 'bind-payload\n' >"${TEST_DIR}/src/file.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mount --bind "${TEST_DIR}/src" "${TEST_DIR}/dst" >"${TEST_DIR}/mount.log" 2>&1
    bind_rc=$?
    content=$(head -n 1 "${TEST_DIR}/dst/file.txt" 2>/dev/null)
    target=$(findmnt -rno TARGET -S "${TEST_DIR}/src" 2>/dev/null | head -n 1)
    umount "${TEST_DIR}/dst" >/dev/null 2>&1

    # 绑定挂载生效的证据是目标路径能读到源端内容，不只是 mount 返回 0。
    content_state="missing"
    [ "${content}" = "bind-payload" ] && content_state="matched"
    target_state="missing"
    [ "${target}" = "${TEST_DIR}/dst" ] && target_state="matched"
    assert_eq "bind=${bind_rc} content=${content_state} findmnt_target=${target_state}" \
        "bind=0 content=matched findmnt_target=matched" \
        "mount --bind must expose src/file.txt at dst with the same content"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    umount "${TEST_DIR}/dst" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
