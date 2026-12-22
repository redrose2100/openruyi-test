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
# @Desc   : svc-resource D01: the system runs a unified cgroup v2 hierarchy
# @TC     : TC-FT-SVC-24

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=60

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl findmnt
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 纯 cgroup v2 才有 cgroup.controllers/cgroup.subtree_control；v1 是 0 字节目录。
    if [ ! -f /sys/fs/cgroup/cgroup.controllers ]; then
        fixture_skip no_cgroup_v2 "missing /sys/fs/cgroup/cgroup.controllers"
    fi
    controllers=$(tr '\n' ' ' <"/sys/fs/cgroup/cgroup.controllers")
    subtree=$(tr '\n' ' ' <"/sys/fs/cgroup/cgroup.subtree_control")
    mount_opts=$(findmnt -no OPTIONS /sys/fs/cgroup 2>/dev/null)
    LOG_INFO "controllers='${controllers}' subtree='${subtree}' mount='${mount_opts}'"
    state="v2"
    case "${mount_opts}" in
    *cgroup2*) ;;
    *) state="not-v2" ;;
    esac

    assert_eq "hierarchy=${state} controllers_present=$([ -n "${controllers}" ] && echo yes || echo no)" \
        "hierarchy=v2 controllers_present=yes" \
        "D01 requires cgroup v2: /sys/fs/cgroup must be cgroup2 with controllers listed"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
