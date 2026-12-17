#!/usr/bin/bash

#Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   chengweibin
# @Contact   :   chengweibin@uniontech.com
# @Date      :   2023-11-02
# @License   :   Mulan PSL v2
# @Desc      :   verification ipmitool command
# ############################################
# shellcheck disable=SC2119
source "${OET_PATH}/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environment preparation."
    modprobe ipmi_watchdog
    modprobe ipmi_poweroff
    modprobe ipmi_devintf
    modprobe ipmi_si
    modprobe ipmi_msghandler
    if [[ ! -e /dev/ipmi0 && ! -e /dev/ipmi/0 && ! -e /dev/ipmidev/0 ]];then
        LOG_WARN "Testing cannot be performed if machine don't support ipmi."
        exit 255
    fi
    DNF_INSTALL "ipmitool"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    ipmitool help
    CHECK_RESULT $? 0 0 "ipmitool -help failed"
    ipmitool sel elist
    CHECK_RESULT $? 0 0 "sel elist failed"
    ipmitool sel clear
    CHECK_RESULT $? 0 0 "sel clear failed"
    ipmitool sel time get
    CHECK_RESULT $? 0 0 "sel time get failed"
    ipmitool sensor list
    CHECK_RESULT $? 0 0 "sensor list"
    ipmitool mc info
    CHECK_RESULT $? 0 0 "mc info failed"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    modprobe -r ipmi_watchdog
    modprobe -r ipmi_poweroff
    modprobe -r ipmi_devintf
    modprobe -r ipmi_si
    modprobe -r ipmi_msghandler
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
