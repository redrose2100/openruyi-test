#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   guochenyang
#@Contact   	:   377012421@qq.com
#@Date          :   2020-07-02 11:00:43
#@License   	:   Mulan PSL v2
#@Desc          :   verification ipvsadm‘s DR_rr model
#####################################
# shellcheck disable=SC1091,SC2154
source ../common/common_ipvs.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    assert_node_reachable 2
    assert_node_reachable 3
    assert_node_reachable 4
    build_env
    ip addr add "$ipvs_vip"/24 dev "${NODE1_NIC}"
    ipvsadm -A -t "$ipvs_vip":80 -s rr
    ipvsadm -a -t "$ipvs_vip":80 -r "$ipvs_ip2":80 -g
    ipvsadm -a -t "$ipvs_vip":80 -r "$ipvs_ip3":80 -g
    SLEEP_WAIT 10
    ipvsadm-save >/etc/sysconfig/ipvsadm
    SLEEP_WAIT 10
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    rs_config_start LVS_DR_RIP_config.sh 2 "${ipvs_ip2}"
    rs_config_start LVS_DR_RIP_config.sh 3 "${ipvs_ip3}"
    curl_vip_6 result_curl.txt
    # 正对照：防火墙动手之前 VIP 必须真的把两台 RS 各命中 3 次；
    # 没有这条，后面的"该 RS 0 次"可能来自拓扑根本没通，而不是防火墙生效。
    CHECK_RESULT "$(grep -wcE "${ipvs_ip2}" ./result_curl.txt)" 3 0 "before firewalld: node2 (${ipvs_ip2}) must answer 3 of 6 requests through VIP ${ipvs_vip}"
    CHECK_RESULT "$(grep -wcE "${ipvs_ip3}" ./result_curl.txt)" 3 0 "before firewalld: node3 (${ipvs_ip3}) must answer 3 of 6 requests through VIP ${ipvs_vip}"
    # 反面对照：起 firewalld 后该 RS 必须不再通过 VIP 应答（生效有滞后，等它收敛）。
    block_rs_with_firewalld 2 "${ipvs_ip2}"
    curl_vip_6 result_curl1.txt
    CHECK_RESULT "$(grep -wcE "${ipvs_ip2}" ./result_curl1.txt)" 0 0 "after firewalld on node2: ${ipvs_ip2} must not answer through VIP ${ipvs_vip}"
    CHECK_RESULT "$(grep -wcE "${ipvs_ip3}" ./result_curl1.txt)" 3 0 "after firewalld on node2: node3 (${ipvs_ip3}) must still answer 3 of 6 requests"
    block_rs_with_firewalld 3 "${ipvs_ip3}"
    curl_vip_6 result_curl1.txt
    CHECK_RESULT "$(grep -wcE "${ipvs_ip2}" ./result_curl1.txt)" 0 0 "after firewalld on node3: ${ipvs_ip2} must not answer through VIP ${ipvs_vip}"
    CHECK_RESULT "$(grep -wcE "${ipvs_ip3}" ./result_curl1.txt)" 0 0 "after firewalld on node3: ${ipvs_ip3} must not answer through VIP ${ipvs_vip}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    clean_env
    LOG_INFO "End to restore the test environment."
}
main "$@"
