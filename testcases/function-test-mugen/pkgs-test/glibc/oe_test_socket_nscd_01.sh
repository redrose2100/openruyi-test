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
# @Author    :   yangxi
# @Contact   :   735811396@qq.com
# @Date      :   2025/10/20
# @License   :   Mulan PSL v2
# @Desc      :   Test nscd.service restart
# #############################################
# shellcheck disable=SC2119
source "${OET_PATH}"/testcases/function-test-mugen/pkgs-test/common/common_lib.sh

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL nscd
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    systemctl start nscd.service
    CHECK_RESULT $? 0 0 "nscd.service start failed"
    systemctl is-active nscd.service | grep -w "active"
    CHECK_RESULT $? 0 0 "nscd.service is not active"
    systemctl reload nscd.service
    CHECK_RESULT $? 0 0 "nscd.service reload failed"
    # /run/nscd/socket 是 %ghost 运行时文件，start 返回与 socket 创建之间可能有延迟，最多等 10s
    nscd_sock_wait=0
    while [ "$nscd_sock_wait" -lt 10 ]; do
        [ -S /run/nscd/socket ] && break
        sleep 1
        nscd_sock_wait=$((nscd_sock_wait + 1))
    done
    test -S /run/nscd/socket
    CHECK_RESULT $? 0 0 "nscd socket file does not exist 10s after start"
    LOG_INFO "nscd socket appeared after ${nscd_sock_wait}s"
    # 反向自证：不存在的 unit 不得被判成 active
    systemctl is-active nscd.nosuchunit | grep -w "active"
    CHECK_RESULT $? 1 0 "unit state check is tautological: a nonexistent unit reported active"
    LOG_INFO "Test nscd name service"
    getent hosts localhost >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "Basic name service should work with nscd"
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "Start environment cleanup."
    systemctl stop nscd.service
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
