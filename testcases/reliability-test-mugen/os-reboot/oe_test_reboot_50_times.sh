#!/usr/bin/bash

# Copyright (c) 2025. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   liujingjing
# @Contact   :   liujingjing25812@163.com
# @Date      :   2025/06/27
# @License   :   Mulan PSL v2
# @Desc      :   Reboot 50 times
# #############################################

# shellcheck disable=SC1091,SC2034
source "./common_reboot.sh"

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    EXECUTE_T="200m"
    flag=0
    while ((flag < 50)); do
        WAIT_NODE_UP 2 180
        CHECK_RESULT $? 0 0 "Node 2 was not reachable before iteration ${flag}."
        P_SSH_CMD --node 2 --cmd "sudo systemctl reboot"
        CHECK_RESULT $? 0 0 "The execution of the 'reboot' command failed."
        SLEEP_WAIT 10
        REMOTE_REBOOT_WAIT 2 180
        CHECK_RESULT $? 0 0 "The attempt to wait for the startup execution failed."
        ((flag++)) || true
    done
    LOG_INFO "End to run test."
}

main "$@"
