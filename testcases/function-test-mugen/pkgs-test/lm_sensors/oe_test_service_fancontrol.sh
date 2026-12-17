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
# @Desc      :   Test fancontrol.service restart
# #############################################
# shellcheck disable=SC2119
source "${OET_PATH}/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL lm_sensors
    expect <<EOF
    log_file /tmp/sensors_log
    spawn sensors-detect
    expect {
        -nocase "*(yes/no*" {
            send "yes\r"
            exp_continue
        }
        -nocase "*press ENTER to continue*" {
            send "\r"
            exp_continue
        }
        -nocase "*overwrite*" {
            send "yes\r"
            exp_continue
        }
        eof
    }
EOF
    if grep "no sensors were detected" /tmp/sensors_log || ! sensors | grep -i fan; then
        LOG_ERROR "The environment does not support testing"
        exit 255
    fi
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    test_execution fancontrol.service
    test_reload fancontrol.service
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    systemctl stop fancontrol.service
    DNF_REMOVE
    rm -rf /tmp/sensors_log
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
