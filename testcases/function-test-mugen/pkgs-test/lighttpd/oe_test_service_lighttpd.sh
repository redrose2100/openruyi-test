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
# @Desc      :   Test lighttpd.service restart
# #############################################
# shellcheck disable=SC2119
source "${OET_PATH}/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL lighttpd
    # lighttpd 包不创建 /var/log/lighttpd（lighttpd.tmpfiles 只覆盖 /run/lighttpd，
    # %files 里 localstatedir 0 命中），服务会 opening errorlog 失败后 Going down；用例自建目录。
    install -d -m 0750 -o lighttpd -g lighttpd /var/log/lighttpd
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    test_execution lighttpd.service
    test_reload lighttpd.service
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    systemctl stop lighttpd.service
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
