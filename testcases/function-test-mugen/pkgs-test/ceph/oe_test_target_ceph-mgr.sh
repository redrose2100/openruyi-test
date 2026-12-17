#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   zengcongwei
# @Contact   :   735811396@qq.com
# @Date      :   2020/12/29
# @License   :   Mulan PSL v2
# @Desc      :   Test ceph-mgr.target restart
# #############################################
# shellcheck disable=SC2034,SC2119

source "$OET_PATH/libs/locallibs/common_lib.sh"
source "$OET_PATH/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"

function pre_test() {
    EXECUTE_T="50m"
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL ceph-mgr
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start to run test."
    test_execution ceph-mgr.target
    systemctl start ceph-mgr.target
    systemctl reload ceph-mgr.target 2>&1 | grep "Job type reload is not applicable for unit ceph-mgr.target"
    CHECK_RESULT $?
    systemctl status ceph-mgr.target | grep "Active: active"
    CHECK_RESULT $?
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
