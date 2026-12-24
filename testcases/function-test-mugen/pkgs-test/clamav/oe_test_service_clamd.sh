#!/usr/bin/bash

# Copyright (c) 2026. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-test
# @Contact   :   openruyi
# @Date      :   2026-12-16
# @License   :   Mulan PSL v2
# @Desc      :   Test clamd.service and /etc/clamav/clamd.conf
# ############################################

source "${OET_PATH}/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "clamav"
    # clamd.service 带 ConditionPathExistsGlob=/var/lib/clamav/main.*|daily.*，
    # 基础镜像没有签名库时服务会被 systemd 直接跳过。先跑一次 freshclam 建库，
    # 否则后面的 is-active/reload 断言无从谈起。
    if ! compgen -G "/var/lib/clamav/main.*" >/dev/null && ! compgen -G "/var/lib/clamav/daily.*" >/dev/null; then
        freshclam --quiet || LOG_WARN "freshclam failed to seed the signature database"
    fi
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    test -f /usr/lib/systemd/system/clamd.service
    CHECK_RESULT $? 0 0 "clamd.service unit file is missing"
    test -f /etc/clamav/clamd.conf
    CHECK_RESULT $? 0 0 "/etc/clamav/clamd.conf is missing"
    test_execution clamd.service
    # 启动条件（签名库）确实不成立时，systemd 按设计跳过该 unit，
    # test_execution 已把它当合法状态处理；此处不再强求 active/reload。
    if [ "$(systemctl show clamd.service -p ConditionResult --value 2>/dev/null)" = "no" ]; then
        LOG_INFO "clamd.service start condition is not met (no signature database), skip active/reload checks"
        return 0
    fi
    systemctl is-active clamd.service | grep -q "^active"
    CHECK_RESULT $? 0 0 "clamd.service is not active"
    test_reload clamd.service
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    systemctl stop clamd.service
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
