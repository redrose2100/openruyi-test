#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   huyahui
# @Contact   :   huyahui8@163.com
# @Date      :   2021/02/04
# @License   :   Mulan PSL v2
# @Desc      :   Processing VRRP instances with unicast multiple interfaces
# #############################################
# shellcheck disable=SC1090

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "keepalived openssh-clients procps selinux-tools"
    # firewalld/selinux are only changed for the duration of this run;
    # post_test restores the state recorded here (NODE1 here, NODE2/NODE3 on their own nodes).
    ORIG_FIREWALLD_ACTIVE=$(systemctl is-active firewalld 2>/dev/null)
    ORIG_SELINUX_MODE=$(getenforce 2>/dev/null)
    command -v firewalld && systemctl stop firewalld
    getenforce | grep Enforcing && setenforce 0
    node1_net_cards=$(TEST_NIC 1)
    node2_net_cards=$(TEST_NIC 2)
    node3_net_cards=$(TEST_NIC 3)
    node2_net_card2=$(echo "$node2_net_cards" | awk -F ' ' '{print $1}')
    node2_net_card3=$(echo "$node2_net_cards" | awk -F ' ' '{print $2}')
    node2_net_card4=$(echo "$node2_net_cards" | awk -F ' ' '{print $3}')
    node2_net_card5=$(echo "$node2_net_cards" | awk -F ' ' '{print $4}')
    node1_net_card2=$(echo "$node1_net_cards" | awk -F ' ' '{print $1}')
    node1_net_card3=$(echo "$node1_net_cards" | awk -F ' ' '{print $2}')
    node3_net_card2=$(echo "$node3_net_cards" | awk -F ' ' '{print $1}')
    node3_net_card3=$(echo "$node3_net_cards" | awk -F ' ' '{print $2}')
    SSH_CMD "systemctl is-active firewalld 2>/dev/null > /tmp/keepalived_fw_state.node2 || true
    command -v getenforce >/dev/null 2>&1 && getenforce 2>/dev/null > /tmp/keepalived_se_state.node2
    systemctl stop firewalld 2>/dev/null || true
    command -v getenforce >/dev/null 2>&1 && getenforce | grep -q Enforcing && setenforce 0 || true
    ip addr add 203.0.113.1/26 dev ${node2_net_card2}
    ip addr add 203.0.113.65/26 dev ${node2_net_card3}
    ip addr add 203.0.113.129/26 dev ${node2_net_card4}
    ip addr add 203.0.113.193/26 dev ${node2_net_card5}" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" || exit 1
    SSH_CMD "ip addr add 2001:db8:1::1/64 dev ${node2_net_card2}
    ip addr add 2001:db8:2::1/64 dev ${node2_net_card3}
    ip addr add 2001:db8:3::1/64 dev ${node2_net_card4}
    ip addr add 2001:db8:4::1/64 dev ${node2_net_card5}" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" || exit 1
    SSH_CMD "sysctl -qw net/ipv4/ip_forward=1
    sysctl -qw net.ipv6.conf.all.forwarding=1" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" || exit 1

    ip addr add 203.0.113.10/26 dev "${node1_net_card2}"
    ip addr add 203.0.113.70/26 dev "${node1_net_card3}"
    ip addr add 192.0.2.1/32 dev lo
    ip addr add 2001:db8:1::10/64 dev "${node1_net_card2}"
    ip addr add 2001:db8:2::10/64 dev "${node1_net_card3}"
    ip addr add 2001:db8::1/128 lo
    ip -6 route add default nexthop via 2001:db8:1::1 nexthop via 2001:db8:2::1

    SSH_CMD "dnf -y install keepalived
    systemctl is-active firewalld 2>/dev/null > /tmp/keepalived_fw_state.node3 || true
    command -v getenforce >/dev/null 2>&1 && getenforce 2>/dev/null > /tmp/keepalived_se_state.node3
    systemctl stop firewalld 2>/dev/null || true
    command -v getenforce >/dev/null 2>&1 && getenforce | grep -q Enforcing && setenforce 0 || true
    ip addr add 203.0.113.140/26 dev ${node3_net_card2}
    ip addr add 203.0.113.200/26 dev ${node3_net_card3}
    ip addr add 192.0.2.2/32 dev lo" "${NODE3_IPV4}" "${NODE3_PASSWORD}" "${NODE3_USER}"
    SSH_CMD "ip addr add 2001:db8:3::10/64 dev ${node3_net_card2}
    ip addr add 2001:db8:4::10/64 dev ${node3_net_card3}
    ip addr add 2001:db8::2/128 dev lo
    ip -6 route add default nexthop via 2001:db8:3::1 nexthop via 2001:db8:4::1" "${NODE3_IPV4}" "${NODE3_PASSWORD}" "${NODE3_USER}"
    DNF_INSTALL "keepalived tcpdump"
    mkdir -p /etc/keepalived
    rm -rf /etc/keepalived/keepalived.conf
    cp keepalived_backup1.conf /etc/keepalived/keepalived.conf
    sed -i "s/node1_net_card2/${node1_net_card2}/g" /etc/keepalived/keepalived.conf
    SSH_SCP keepalived_backup2.conf "${NODE3_USER}"@"${NODE3_IPV4}":/tmp/keepalived_node3.conf "${NODE3_PASSWORD}"
    SSH_CMD "mkdir -p /etc/keepalived && cp -f /tmp/keepalived_node3.conf /etc/keepalived/keepalived.conf && sed -i 's/node3_net_card2/${node3_net_card2}/g' /etc/keepalived/keepalived.conf" "${NODE3_IPV4}" "${NODE3_PASSWORD}" "${NODE3_USER}"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start executing testcase."
    keepalived -P -f /etc/keepalived/keepalived.conf
    CHECK_RESULT $?
    SSH_CMD "keepalived -P -f /etc/keepalived/keepalived.conf" "${NODE3_IPV4}" "${NODE3_PASSWORD}" "${NODE3_USER}"
    CHECK_RESULT $?
    SLEEP_WAIT 3
    timeout 30 tcpdump -nne -i "${node1_net_card2}" host 192.0.2.1 or host 192.0.2.2 or host 2001:db8::1 or host 2001:db8::2 > tcpdump_pack 2>&1 &
    local pid=$!
    SLEEP_WAIT 30
    kill -9 $pid || true
    grep -qE '192\.0\.2\.[12] > 192\.0\.2\.[12]: VRRPv[23]|2001:db8::[12] > 2001:db8::[12]: VRRPv[23]' tcpdump_pack
    CHECK_RESULT $? 0 0 "Failed to vrrp advertisement captured!"
    LOG_INFO "Finish testcase execution."
}
function post_test() {
    LOG_INFO "start environment cleanup."
    pgrep -f keepalived.conf | xargs kill -9
    rm -rf /run/keepalived.pid tcpdump_pack2 tcpdump_pack
    DNF_REMOVE "$@"
    rm -rf /etc/keepalived/
    ip -6 route del default nexthop via 2001:db8:1::1 nexthop via 2001:db8:2::1
    ip addr del 2001:db8::1/128 dev lo
    ip addr del 2001:db8:1::10/64 dev "${node1_net_card2}"
    ip addr del 2001:db8:2::10/64 dev "${node1_net_card3}"
    ip addr del 203.0.113.10/26 dev "${node1_net_card2}"
    ip addr del 203.0.113.70/26 dev "${node1_net_card3}"
    ip addr del 192.0.2.1/32 dev lo
    ip addr del 2001:db8::ff/128 dev lo
    ip addr del 192.0.2.255/32 dev lo
    SSH_CMD "kill -9 \$(pgrep -f keepalived.conf);" "${NODE3_IPV4}" "${NODE3_PASSWORD}" "${NODE3_USER}"
    SSH_CMD "rm -rf /run/keepalived.pid;
    dnf -y remove keepalived;
    rm -rf /etc/keepalived/;
    ip addr del 203.0.113.140/26 dev ${node3_net_card2};
    ip addr del 203.0.113.200/26 dev ${node3_net_card3};
    ip addr del 192.0.2.2/32 dev lo;
    ip -6 route del default nexthop via 2001:db8:3::1 nexthop via 2001:db8:4::1;
    ip addr del 2001:db8:3::10/64 dev ${node3_net_card2};
    ip addr del 2001:db8:4::10/64 dev ${node3_net_card3};
    ip addr del 2001:db8::2/128 dev lo;
    ip addr del 2001:db8::ff/128 dev lo;
    ip addr del 192.0.2.255/32 dev lo;" "${NODE3_IPV4}" "${NODE3_PASSWORD}" "${NODE3_USER}"
    SSH_CMD "rm -rf /run/keepalived.pid;
    dnf -y remove keepalived;
    rm -rf /etc/keepalived/;
    sysctl -qw net/ipv4/ip_forward=0
    sysctl -qw net.ipv6.conf.all.forwarding=0
    ip addr del 203.0.113.1/26 dev ${node2_net_card2};
    ip addr del 203.0.113.65/26 dev ${node2_net_card3};
    ip addr del 203.0.113.129/26 dev ${node2_net_card4};
    ip addr del 203.0.113.193/26 dev ${node2_net_card5};
    ip addr del 2001:db8:1::1/64 dev ${node2_net_card2};
    ip addr del 2001:db8:2::1/64 dev ${node2_net_card3};
    ip addr del 2001:db8:3::1/64 dev ${node2_net_card4};
    ip addr del 2001:db8:4::1/64 dev ${node2_net_card5};" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    case "${ORIG_SELINUX_MODE:-}" in
    Enforcing) setenforce 1 ;;
    Permissive) setenforce 0 ;;
    *) LOG_WARN "Original selinux mode unknown, skip selinux restore." ;;
    esac
    if [ "${ORIG_FIREWALLD_ACTIVE}" = "active" ]; then
        systemctl start firewalld || LOG_WARN "Failed to restart firewalld to its original state."
    fi
    SSH_CMD "
    if [ \"\$(cat /tmp/keepalived_fw_state.node2 2>/dev/null)\" = \"active\" ]; then
        systemctl start firewalld 2>/dev/null || true;
    fi;
    if [ \"\$(cat /tmp/keepalived_se_state.node2 2>/dev/null)\" = \"Enforcing\" ]; then
        setenforce 1 2>/dev/null || true;
    elif [ \"\$(cat /tmp/keepalived_se_state.node2 2>/dev/null)\" = \"Permissive\" ]; then
        setenforce 0 2>/dev/null || true;
    fi;
    rm -f /tmp/keepalived_fw_state.node2 /tmp/keepalived_se_state.node2
    " "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "
    if [ \"\$(cat /tmp/keepalived_fw_state.node3 2>/dev/null)\" = \"active\" ]; then
        systemctl start firewalld 2>/dev/null || true;
    fi;
    if [ \"\$(cat /tmp/keepalived_se_state.node3 2>/dev/null)\" = \"Enforcing\" ]; then
        setenforce 1 2>/dev/null || true;
    elif [ \"\$(cat /tmp/keepalived_se_state.node3 2>/dev/null)\" = \"Permissive\" ]; then
        setenforce 0 2>/dev/null || true;
    fi;
    rm -f /tmp/keepalived_fw_state.node3 /tmp/keepalived_se_state.node3
    " "${NODE3_IPV4}" "${NODE3_PASSWORD}" "${NODE3_USER}"

    LOG_INFO "Finish environment cleanup!"
}
main "$@"
