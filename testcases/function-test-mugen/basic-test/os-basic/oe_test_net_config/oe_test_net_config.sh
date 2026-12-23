#!/usr/bin/bash

#Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   doraemon2020
# @Contact   :   xcl_job@163.com
# @Date      :   2020-04-09 10:52:41
# @License   :   Mulan PSL v2
# @Desc      :   Add/remove virtual network card
# ############################################
# shellcheck disable=SC1091

source ../common/net_lib.sh
function config_params() {
    LOG_INFO "Start to config params of the case."
    ip_set=$(Randomly_generate_ip)
    vir_eth=${NODE2_NIC}
    LOG_INFO "End to config params of the case."
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # openRuyi has no net-tools package; ifconfig comes from inetutils
    # (SPECS/inetutils/inetutils.spec). run_test drives ifconfig on node 2, so
    # assert the tool there and fail the case when it is absent: a package name
    # that does not exist must never turn this case into a pass. Nothing is
    # installed here on purpose.
    ifconfig_path=$(P_SSH_CMD --node 2 --cmd "command -v ifconfig")
    ifconfig_rc=$?
    inetutils_rpmq=$(P_SSH_CMD --node 2 --cmd "rpm -q inetutils")
    LOG_INFO "node 2 command -v ifconfig (rc=${ifconfig_rc}): '${ifconfig_path}'"
    LOG_INFO "node 2 rpm -q inetutils: ${inetutils_rpmq}"
    if [ "${ifconfig_rc}" -ne 0 ] || [ -z "${ifconfig_path}" ]; then
        LOG_ERROR "ifconfig not found on node 2; the virtual NIC checks cannot run"
        ((exec_result++))
        LOG_ERROR "${BASH_SOURCE[0]} line ${LINENO}"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    P_SSH_CMD --node 2 --cmd "ifconfig ${vir_eth}:1 ${ip_set}/24 broadcast 255.255.255.0 up"
    CHECK_RESULT $?
    SLEEP_WAIT 3
    ping -c 3 "${ip_set}"
    CHECK_RESULT $?
    P_SSH_CMD --node 2 --cmd "ifconfig ${vir_eth}:1 down"
    SLEEP_WAIT 3
    ping -c 3 "${ip_set}"
    CHECK_RESULT $? 1
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
