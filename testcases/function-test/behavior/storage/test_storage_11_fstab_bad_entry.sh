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
# @Desc   : storage: a malformed /etc/fstab line is rejected by mount -a (no silent skip)
# @TC     : TC-FT-STO-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_storage_11_fstab_bad_entry"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mount
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ ! -f /etc/fstab ]; then
        LOG_ERROR "Precondition failed: /etc/fstab is missing (expected a distribution fstab, actual absent)"
        exit 1
    fi
    cp -f /etc/fstab "${TEST_DIR}/fstab.bad"
    # 8 个字段、未知 fs 类型且设备不存在的坏项：mount -a 必须报错退出。
    printf 'oeft-no-such-device /tmp/oeft-no-such-mnt ext4 defaults 0 0\n' >>"${TEST_DIR}/fstab.bad"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # --fake 只做 fstab 解析与设备校验，不真正挂载；-T 指定副本，绝不碰 /etc/fstab。
    mount --fake -a -T "${TEST_DIR}/fstab.bad" >"${TEST_DIR}/mount.out" 2>&1
    mount_rc=$?
    detail=$(tr '\n' '|' <"${TEST_DIR}/mount.out")
    LOG_INFO "mount --fake rc=${mount_rc} output='${detail}'"
    state="accepted"
    [ "${mount_rc}" -ne 0 ] && state="rejected"

    assert_eq "bad_fstab=${state}" \
        "bad_fstab=rejected" \
        "mount -a must reject an fstab line whose device does not exist instead of skipping it"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
