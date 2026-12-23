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
# @Desc      :   matrix cgroup: memory systemd unit attribution
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"
source "${OET_PATH}/testcases/lib/matrix_cgroup.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_cgroup_09_memory_systemd_unit_attribution"
CG_NAME="ft_matrix_test_cgroup_09_memory_systemd_unit_attribution"
CG="${CGROUP_ROOT}/${CG_NAME}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    cgroup_detect_version >/dev/null
    cgroup_require_version 2; matrix_require_tools python3; cgroup_prepare "${CG_NAME}" memory; cgroup_temp_unit_start "ft_matrix_unit_09"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    unit_cg=$(systemctl show -p ControlGroup --value "${CGROUP_UNIT}" 2>/dev/null)
    unit_dir="/sys/fs/cgroup${unit_cg}"
    unit_file="${unit_dir}/memory.max"
    file_state="absent"
    [ -e "${unit_file}" ] && file_state="present"
    proc_line=$(grep -m 1 '' "/proc/${CGROUP_UNIT_PID}/cgroup" 2>/dev/null)
    proc_state="missed"
    case "${proc_line}" in
    *"${CGROUP_UNIT}"*) proc_state="attributed" ;;
    esac
    assert_eq "unit='${CGROUP_UNIT}' control_group='${unit_cg:-<none>}' file='${unit_file}' file_state=${file_state} proc_cgroup='${proc_line:-<none>}' proc_state=${proc_state}" \
        "control_group=nonempty file_state=present proc_state=attributed" \
        "a systemd unit must expose the memory controller file and its main process must be attributed to the unit cgroup"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cgroup_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
