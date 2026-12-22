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
# @Desc   : storage: an fstab entry with a non-existent UUID is rejected, not silently ignored
# @TC     : TC-FT-STO-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_storage_13_fstab_missing_uuid"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mount
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/mnt"
    cp -f /etc/fstab "${TEST_DIR}/fstab.uuid"
    printf 'UUID=deadbeef-0000-0000-0000-000000000000 %s ext4 defaults 0 0\n' "${TEST_DIR}/mnt" >>"${TEST_DIR}/fstab.uuid"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mount --fake -a -T "${TEST_DIR}/fstab.uuid" >"${TEST_DIR}/mount.out" 2>&1
    mount_rc=$?
    detail=$(tr '\n' '|' <"${TEST_DIR}/mount.out")
    LOG_INFO "mount --fake rc=${mount_rc} output='${detail}'"
    state="accepted"
    [ "${mount_rc}" -ne 0 ] && state="rejected"

    # 不可解析的 UUID 必须在启动时暴露，而不是让 /etc/fstab 静默少挂一个文件系统。
    assert_eq "missing_uuid_entry=${state}" \
        "missing_uuid_entry=rejected" \
        "mount -a must fail on an fstab UUID that does not exist on this system"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
