#!/usr/bin/bash

# Copyright (c) 2025. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   liujingjing
# @Contact   :   liujingjing25812@163.com
# @Date      :   2025/09/16
# @License   :   Mulan PSL v2
# @Desc      :   Test cloud-init-network.service restart
# #############################################
# shellcheck disable=SC1090

source "${OET_PATH}/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"

# Report 174: the log stops at "+ systemctl restart cloud-init-network.service"
# and nothing follows - no further output, no platform AI section - so that
# restart does not return. test_restart() in common/common_lib.sh issues that
# restart without any bound, so only this case caps it: 60s for the restart
# alone, then status/show/journal evidence and exit 1. Every other systemctl
# call (stop/start/status in test_restart, the sshd restart in post_test) passes
# through untouched, so the assertions in common_lib stay as they are.
function systemctl() {
    local unit="$2"
    local rst_rc
    if [ "$1" == "restart" ] && [ "${unit}" == "cloud-init-network.service" ]; then
        timeout 60 systemctl restart "${unit}"
        rst_rc=$?
        if [ "${rst_rc}" -eq 124 ]; then
            LOG_ERROR "systemctl restart ${unit} did not return within 60s"
            command systemctl status "${unit}" --no-pager
            command systemctl show -p ActiveState,SubState,ExecMainStatus,Result "${unit}"
            journalctl -u "${unit}" --no-pager | tail -50
            exit 1
        fi
        return "${rst_rc}"
    fi
    command systemctl "$@"
}

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL cloud-init
    if rpm -ql cloud-init | grep -q "cloud-init-network.service"; then
        LOG_INFO "cloud-init-network.service exists"
    else
        LOG_INFO "cloud-init-network.service is not exist"
        exit 255
    fi
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    test_execution cloud-init-network.service
    test_reload cloud-init-network.service
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    sed -i "s/PasswordAuthentication no/PasswordAuthentication yes/g" /etc/ssh/sshd_config
    rm -rf /etc/ssh/sshd_config.d
    systemctl restart sshd
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
