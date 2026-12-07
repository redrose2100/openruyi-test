#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   huangrong
# @Contact   :   1820463064@qq.com
# @Date      :   2020/10/23
# @License   :   Mulan PSL v2
# @Desc      :   Test initrd-parse-etc.service restart
# #############################################

source "../common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environment preparation."
    # 与 initrd-cleanup 相同：在已启动的系统中 touch /etc/initrd-release 后
    # start initrd-parse-etc 会拉起 initrd-switch-root 关机链，SSH 立即断连
    # （报告 164 中本用例导致 systemd 套件剩余 150 个用例未执行）。
    # 不再启动该 unit，只校验 unit 文件存在与静态状态。
    systemctl cat initrd-parse-etc.service >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "initrd-parse-etc.service unit file is missing"
    LOG_INFO "Finish environment preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    test_oneshot initrd-parse-etc.service 'inactive (dead)'
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "Start environment cleanup."
    rm -rf /etc/initrd-release
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
