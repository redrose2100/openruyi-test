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
# @Desc      :   Test initrd-cleanup.service restart
# #############################################

source "../common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environment preparation."
    # initrd-cleanup.service 只应在 initrd 阶段运行。在已启动的系统中 touch
    # /etc/initrd-release 后再 start，会连带触发 initrd-switch-root 对运行中的
    # 系统执行切换根/关机，SSH 随即断连（报告 159 中本用例导致 systemd 套件
    # 剩余 151 个用例未执行；加 timeout 也无法阻止这个异步关机链）。
    # 因此不再启动该 unit，只校验其加载状态、Result 与本套件共有的
    # enable/disable、journal 检查。
    systemctl cat initrd-cleanup.service >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "initrd-cleanup.service unit file is missing"
    LOG_INFO "Finish environment preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    test_oneshot initrd-cleanup.service 'inactive (dead)'
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "Start environment cleanup."
    rm -rf /etc/initrd-release
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
