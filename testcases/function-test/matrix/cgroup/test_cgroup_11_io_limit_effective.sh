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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   matrix cgroup: io limit effective
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"
source "${OET_PATH}/testcases/lib/matrix_cgroup.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_cgroup_11_io_limit_effective"
CG_NAME="ft_matrix_test_cgroup_11_io_limit_effective"
CG="${CGROUP_ROOT}/${CG_NAME}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    cgroup_detect_version >/dev/null
    cgroup_require_version 2; matrix_require_tools lsblk; matrix_fs_prepare ext4 64M io11; mount -t ext4 "${MATRIX_DEV}" "${MATRIX_MNT}" >"${TEST_DIR}/fsmount.log" 2>&1 || { LOG_ERROR "Precondition failed: mount ext4 for io case failed: $(matrix_evidence "${TEST_DIR}/fsmount.log")"; exit 1; }; cgroup_prepare "${CG_NAME}" io
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    devid=$(lsblk -ndo MAJ:MIN "${MATRIX_DEV}" 2>/dev/null | tr -d ' ')
    printf '%s rbps=1048576\n' "${devid}" >"${CG}/io.max" 2>"${TEST_DIR}/limit.err"
    limit_rc=$?
    limit=$(cat "${CG}/io.max" 2>/dev/null)
    dd if=/dev/zero of="${MATRIX_MNT}/io.bin" bs=1M count=2 conv=fsync >"${TEST_DIR}/dd.log" 2>&1
    dd_rc=$?
    stat_line=$(grep -- "${devid}" "${CG}/io.stat" 2>/dev/null | head -n 1)
    assert_eq "devid='${devid}' limit_rc=${limit_rc} io.max='${limit}' dd_rc=${dd_rc} io.stat='${stat_line:-<none>}' err='$(matrix_evidence "${TEST_DIR}/limit.err")'" \
        "devid=nonempty limit_rc=0 io.max='${devid} rbps=1048576' dd_rc=0 io.stat=nonempty" \
        "io.max must accept a byte-rate limit and account the loop device in io.stat"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    matrix_fs_cleanup
    cgroup_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
