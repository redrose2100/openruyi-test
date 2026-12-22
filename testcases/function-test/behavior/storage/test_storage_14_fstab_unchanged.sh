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
# @Desc   : storage: fstab experiments never touch the real /etc/fstab
# @TC     : TC-FT-STO-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_storage_14_fstab_unchanged"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mount md5sum
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    cp -f /etc/fstab "${TEST_DIR}/fstab.before"
    cp -f /etc/fstab "${TEST_DIR}/fstab.work"
    printf '# oeft scratch entry\n' >>"${TEST_DIR}/fstab.work"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before=$(md5sum /etc/fstab | awk '{print $1}')
    mount --fake -a -T "${TEST_DIR}/fstab.work" >"${TEST_DIR}/mount.out" 2>&1
    mount_rc=$?
    after=$(md5sum /etc/fstab | awk '{print $1}')
    same="no"
    [ "${before}" = "${after}" ] && same="yes"
    LOG_INFO "/etc/fstab md5 before=${before} after=${after} mount_rc=${mount_rc}"

    assert_eq "fstab_unchanged=${same}" \
        "fstab_unchanged=yes" \
        "temporary fstab edits must not leak into /etc/fstab (isolation requirement)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
