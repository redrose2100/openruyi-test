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
#@Date      	:   2020-07-08 09:00:43
#@License   	:   Mulan PSL v2
#@Desc      	:   verification ipvsadm‘s TUN_rr model
#####################################
# shellcheck disable=SC1091,SC2154
source ../common/common_ipvs.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # ip_forward 是系统状态：先存原值，post_test 按原值恢复（不能写死回 0）。
    IPVS_IP_FORWARD_PRE=$(cat /proc/sys/net/ipv4/ip_forward)
    echo "1" >/proc/sys/net/ipv4/ip_forward
    lsmod | grep ipip || modprobe ipip
    ip link set dev tunl0 up
    assert_node_reachable 2
    assert_node_reachable 3
    assert_node_reachable 4
    build_env
    # RS 侧脚本在 pre_test 就下发并回读，run_test 不再依赖 cwd 下的 ./../common。
    rs_config_stage LVS_TUN_RIP_config.sh 2 3
    # VIP 必须绑成 /32：VIP 取自 node1 管理网段，绑 /24 到 tunl0 会给管理网段
    # 再插一条 connected 路由，node2/3/4 的 SSH 立刻全部超时（227 实测）。
    if ! add_vip_on_tunl0; then
        CHECK_RESULT 1 0 0 "VIP ${ipvs_vip} cannot be bound on tunl0 without stealing the management route"
        exit 1
    fi
    ipvsadm -A -t "$ipvs_vip":80 -s wlc
    ipvsadm -a -t "$ipvs_vip":80 -r "$ipvs_ip2":80 -g -w 2
    ipvsadm -a -t "$ipvs_vip":80 -r "$ipvs_ip3":80 -g -w 1
    SLEEP_WAIT 10
    ipvsadm-save >/etc/sysconfig/ipvsadm
    SLEEP_WAIT 10
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    rs_config_start LVS_TUN_RIP_config.sh 2 "${ipvs_ip2}"
    rs_config_start LVS_TUN_RIP_config.sh 3 "${ipvs_ip3}"
    curl_vip_6 result_curl.txt
    CHECK_RESULT "$(grep -wcE "${ipvs_ip2}" ./result_curl.txt)" 4
    CHECK_RESULT "$(grep -wcE "${ipvs_ip3}" ./result_curl.txt)" 2
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    clean_tun_env
    clean_env
    LOG_INFO "End to restore the test environment."
}
main "$@"
