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
# @Desc      :   Test initrd-udevadm-cleanup-db.service restart
# #############################################

source "../common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environment preparation."
    # 同 initrd-cleanup/parse-etc：运行中的系统 start initrd 单元会连带
    # initrd-switch-root 关机，SSH 断连并让剩余用例全部 blocked。
    # 只校验 unit 文件存在，不做启动。
    systemctl cat initrd-udevadm-cleanup-db.service >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "initrd-udevadm-cleanup-db.service unit file is missing"
    LOG_INFO "Finish environment preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    test_oneshot initrd-udevadm-cleanup-db.service 'inactive (dead)'
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "Start environment cleanup."
    rm -rf /etc/initrd-release
    LOG_INFO "Finish environment cleanup!"
}
main "$@"
