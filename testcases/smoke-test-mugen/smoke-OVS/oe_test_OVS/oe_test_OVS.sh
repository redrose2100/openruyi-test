#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   zengcongwei
# @Contact   :   735811396@qq.com
# @Date      :   2020/5/21
# @License   :   Mulan PSL v2
# @Desc      :   Test OVS
# #############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ip netns list|awk '{print $1}'|xargs ip netns delete
    DNF_INSTALL "openvswitch selinux-tools"
    if getenforce | grep -i Enforcing; then
        setenforce 0
        result_flag=1
    fi
    systemctl start openvswitch
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    ip netns add ns_1
    CHECK_RESULT $? 0 0 "ip netns add ns_1 failed: rc=$?"
    ip netns list | grep ns_1
    CHECK_RESULT $? 0 0 "ip netns list | grep ns_1 failed: rc=$?"
    ip netns add ns_2
    CHECK_RESULT $? 0 0 "ip netns add ns_2 failed: rc=$?"
    ip netns list | grep ns_2
    CHECK_RESULT $? 0 0 "ip netns list | grep ns_2 failed: rc=$?"
    if ! grep docker /proc/1/cgroup; then
        ovs-vsctl add-br br0
        CHECK_RESULT $? 0 0 "ovs-vsctl add-br br0 failed: rc=$?"
        ip a | grep -w br0
        CHECK_RESULT $? 0 0 "ip a | grep -w br0 failed: rc=$?"
        ovs-vsctl add-port br0 tap1 -- set Interface tap1 type=internal
        CHECK_RESULT $? 0 0 "ovs-vsctl add-port br0 tap1 -- set Interface tap1 type=internal failed: rc=$?"
        ip a | grep tap1
        CHECK_RESULT $? 0 0 "ip a | grep tap1 failed: rc=$?"
        ip link set tap1 netns ns_1
        CHECK_RESULT $? 0 0 "ip link set tap1 netns ns_1 failed: rc=$?"
        ip a | grep tap1
        CHECK_RESULT $? 1 0 "ip a | grep tap1 should exit non-zero, expected rc=1, actual rc=$?"
        ip netns exec ns_1 ip link set dev tap1 up
        CHECK_RESULT $? 0 0 "ip netns exec ns_1 ip link set dev tap1 up failed: rc=$?"
        ip netns list | grep ns_1 | grep "id: 0"
        CHECK_RESULT $? 0 0 "ip netns list | grep ns_1 | grep \"id: 0\" failed: rc=$?"
        ovs-vsctl add-port br0 tap2 -- set Interface tap2 type=internal
        CHECK_RESULT $? 0 0 "ovs-vsctl add-port br0 tap2 -- set Interface tap2 type=internal failed: rc=$?"
        ip a | grep tap2
        CHECK_RESULT $? 0 0 "ip a | grep tap2 failed: rc=$?"
        ip link set tap2 netns ns_2
        CHECK_RESULT $? 0 0 "ip link set tap2 netns ns_2 failed: rc=$?"
    fi
    ip a | grep tap2
    CHECK_RESULT $? 1 0 "ip a | grep tap2 should exit non-zero, expected rc=1, actual rc=$?"
    if ! grep docker /proc/1/cgroup; then
         ip netns exec ns_2 ip link set dev tap2 up
         CHECK_RESULT $? 0 0 "ip netns exec ns_2 ip link set dev tap2 up failed: rc=$?"
         ip netns list | grep ns_2 | grep "id: 1"
         CHECK_RESULT $? 0 0 "ip netns list | grep ns_2 | grep \"id: 1\" failed: rc=$?"
         ip netns exec ns_1 ip addr add 10.1.1.1/24 dev tap1
         CHECK_RESULT $? 0 0 "ip netns exec ns_1 ip addr add 10.1.1.1/24 dev tap1 failed: rc=$?"
    fi
    ip --all netns exec echo hello | grep -A 1 "netns: ns_1" | grep hello
    CHECK_RESULT $? 0 0 "ip --all netns exec echo hello | grep -A 1 \"netns: ns_1\" | grep hello failed: rc=$?"
    if ! grep docker /proc/1/cgroup; then
        ip netns exec ns_2 ip addr add 10.1.1.2/24 dev tap2
        CHECK_RESULT $? 0 0 "ip netns exec ns_2 ip addr add 10.1.1.2/24 dev tap2 failed: rc=$?"
    fi
    ip --all netns exec echo hello | grep -A 1 "netns: ns_2" | grep hello
    CHECK_RESULT $? 0 0 "ip --all netns exec echo hello | grep -A 1 \"netns: ns_2\" | grep hello failed: rc=$?"
    ip netns exec ns_1 ip link set lo up
    CHECK_RESULT $? 0 0 "ip netns exec ns_1 ip link set lo up failed: rc=$?"
    ip netns exec ns_2 ip link set lo up
    CHECK_RESULT $? 0 0 "ip netns exec ns_2 ip link set lo up failed: rc=$?"
    if ! grep docker /proc/1/cgroup; then
        ip netns exec ns_2 ping -c 3 10.1.1.1
        CHECK_RESULT $? 0 0 "ip netns exec ns_2 ping -c 3 10.1.1.1 failed: rc=$?"
        ovs-vsctl del-br br0
        CHECK_RESULT $? 0 0 "ovs-vsctl del-br br0 failed: rc=$?"
    fi
    ip a | grep -w br0
    CHECK_RESULT $? 1 0 "ip a | grep -w br0 should exit non-zero, expected rc=1, actual rc=$?"
    ip netns delete ns_1
    CHECK_RESULT $? 0 0 "ip netns delete ns_1 failed: rc=$?"
    ip netns list | grep ns_1
    CHECK_RESULT $? 1 0 "ip netns list | grep ns_1 should exit non-zero, expected rc=1, actual rc=$?"
    ip netns delete ns_2
    CHECK_RESULT $? 0 0 "ip netns delete ns_2 failed: rc=$?"
    ip netns list | grep ns_2
    CHECK_RESULT $? 1 0 "ip netns list | grep ns_2 should exit non-zero, expected rc=1, actual rc=$?"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    systemctl stop openvswitch
    # result_flag 只在需要恢复 SELinux 时被置 1；未置位时原写成 `if $result_flag -eq 1`，
    # 空值会展开成 `if -eq 1` 并报 "-eq: command not found"（267 实测 line 112）。
    if [ "${result_flag:-0}" -eq 1 ]; then
        setenforce 1
    fi
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}
main "$@"
