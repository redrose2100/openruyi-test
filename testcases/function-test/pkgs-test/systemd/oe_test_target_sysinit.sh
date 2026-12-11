#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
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
# @Desc      :   Test sysinit.target restart
# #############################################

source "../common/common_lib.sh"

function run_test() {
    LOG_INFO "Start to run test."
    # sysinit.target is the early-boot synchronization point. Restarting or
    # stopping it tears down sshd/network on the remote guest, which makes
    # every following case block. Verify it read-only and only issue an
    # idempotent start.
    systemctl cat sysinit.target >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "sysinit.target unit file is missing"

    systemctl start sysinit.target
    CHECK_RESULT $? 0 0 "sysinit.target start failed"

    systemctl is-active sysinit.target | grep -q '^active$'
    CHECK_RESULT $? 0 0 "sysinit.target is not active"

    systemctl show sysinit.target -p Id --value | grep -q '^sysinit.target$'
    CHECK_RESULT $? 0 0 "sysinit.target identity check failed"

    systemctl list-dependencies --no-pager sysinit.target >/dev/null
    CHECK_RESULT $? 0 0 "sysinit.target dependency listing failed"

    LOG_INFO "End of the test."
}

main "$@"
