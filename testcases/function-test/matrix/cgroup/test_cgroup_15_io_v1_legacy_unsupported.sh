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
# @Desc      :   matrix cgroup: io v1 legacy unsupported
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"
source "${OET_PATH}/testcases/lib/matrix_cgroup.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_cgroup_15_io_v1_legacy_unsupported"
CG_NAME="ft_matrix_test_cgroup_15_io_v1_legacy_unsupported"
CG="${CGROUP_ROOT}/${CG_NAME}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    cgroup_detect_version >/dev/null
    cgroup_require_version 2
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    exists="absent"
    [ -e "/sys/fs/cgroup/blkio/blkio.throttle.read_bps_device" ] && exists="present"
    expected="present"
    [ "${CGROUP_VERSION}" = "2" ] && expected="absent"
    if [ "${expected}" = "absent" ]; then
        LOG_INFO "explicit-unsupported: cgroup v2 detected, legacy io interface /sys/fs/cgroup/blkio/blkio.throttle.read_bps_device is intentionally absent"
    fi
    assert_eq "cgroup_version=v${CGROUP_VERSION:-unknown} legacy=/sys/fs/cgroup/blkio/blkio.throttle.read_bps_device legacy_state=${exists} listing='$(ls -1 /sys/fs/cgroup 2>/dev/null | tr '\n' ' ')'" \
        "legacy_state=${expected}" \
        "cgroup v2 must not expose the v1 io interface; its absence is the explicit unsupported verdict"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cgroup_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
