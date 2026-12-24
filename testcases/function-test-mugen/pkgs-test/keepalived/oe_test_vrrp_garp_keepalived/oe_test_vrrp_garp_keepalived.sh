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
# @Desc      :   VRRP_ garp_ Interval is set to a value of 0.2, and five groups of gratuitous ARP messages are sent every 120 seconds
# #############################################
# shellcheck disable=SC1090

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "keepalived procps selinux-tools"
    # firewalld/selinux are only changed for the duration of this run;
    # post_test restores the state recorded here.
    ORIG_FIREWALLD_ACTIVE=$(systemctl is-active firewalld 2>/dev/null)
    ORIG_SELINUX_MODE=$(getenforce 2>/dev/null)
    command -v firewalld && systemctl stop firewalld
    getenforce | grep Enforcing && setenforce 0
    # keepalived must not run on the management NIC: its gratuitous ARP flood
    # knocks the platform's SSH session out and the case is recorded as blocked
    # (three rounds: suites 173/218/227). Use a provisioned extra NIC instead.
    # TEST_NIC returns this node's non-primary NICs; the platform only exports
    # the primary NIC as the scalar NODE1_NIC, so take the first extra one.
    extra_nic=$(TEST_NIC 1 | awk '{print $1}')
    if [ -z "${extra_nic}" ] || ! ip -o link show "${extra_nic}" >/dev/null 2>&1 || [ "${extra_nic}" = "${NODE1_NIC}" ]; then
        LOG_ERROR "Extra NIC unusable: extra_nic='${extra_nic}', NODE1_NIC='${NODE1_NIC}'. ip -o link show: $(ip -o link show | tr '\n' '|') ; ls /sys/class/net: $(ls /sys/class/net | tr '\n' ' ')"
        exit 1
    fi
    LOG_INFO "VRRP runs on extra NIC ${extra_nic}; primary NIC ${NODE1_NIC} is not touched."
    mkdir -p /etc/keepalived
    touch /etc/keepalived/keepalived.conf
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start executing testcase."
    echo "global_defs {
       router_id fw-1
       vrrp_garp_master_delay 5
       vrrp_garp_master_repeat 5
       vrrp_garp_lower_prio_delay 5
       vrrp_garp_lower_prio_repeat 5
       vrrp_garp_master_refresh 120
       vrrp_garp_master_refresh_repeat 2
       vrrp_garp_interval 0.2
       vrrp_gna_interval 0.2
}
vrrp_instance VI_11 {
       priority 100
       state MASTER
       interface ${extra_nic}
       virtual_router_id 11
       advert_int 1
       virtual_ipaddress {
        192.168.111.111 dev ${extra_nic} label ${extra_nic}:1
        192.168.111.112 dev ${extra_nic} label ${extra_nic}:2
        192.168.111.113 dev ${extra_nic} label ${extra_nic}:3
        192.168.111.114 dev ${extra_nic} label ${extra_nic}:4
        }
       smtp_alert
}" >/etc/keepalived/keepalived.conf
    # GARP messages are console-only on this image (syslog/journal capture
    # neither), so run keepalived with -l and collect its output directly.
    keepalived --dont-fork -D -l -f /etc/keepalived/keepalived.conf >/tmp/keepalived_garp.log 2>&1 &
    ka_pid=$!
    SLEEP_WAIT 10
    kill -0 "$ka_pid"
    CHECK_RESULT $? 0 0 "keepalived failed to stay running; log tail: $(tail -n 20 /tmp/keepalived_garp.log | tr '\n' '|')"
    SLEEP_WAIT 105
    kill -9 "$ka_pid" 2>/dev/null || true
    garp_count=$(grep -c "Sending gratuitous ARP on ${extra_nic} for 192.168.111.111" /tmp/keepalived_garp.log)
    test "$garp_count" -gt 1
    CHECK_RESULT $? 0 0 "GARP for 192.168.111.111 on ${extra_nic} sent ${garp_count} time(s), expected > 1; log tail: $(tail -n 20 /tmp/keepalived_garp.log | tr '\n' '|')"
    garp_count=$(grep -c "Sending gratuitous ARP on ${extra_nic} for 192.168.111.112" /tmp/keepalived_garp.log)
    test "$garp_count" -gt 1
    CHECK_RESULT $? 0 0 "GARP for 192.168.111.112 on ${extra_nic} sent ${garp_count} time(s), expected > 1; log tail: $(tail -n 20 /tmp/keepalived_garp.log | tr '\n' '|')"
    garp_count=$(grep -c "Sending gratuitous ARP on ${extra_nic} for 192.168.111.113" /tmp/keepalived_garp.log)
    test "$garp_count" -gt 1
    CHECK_RESULT $? 0 0 "GARP for 192.168.111.113 on ${extra_nic} sent ${garp_count} time(s), expected > 1; log tail: $(tail -n 20 /tmp/keepalived_garp.log | tr '\n' '|')"
    garp_count=$(grep -c "Sending gratuitous ARP on ${extra_nic} for 192.168.111.114" /tmp/keepalived_garp.log)
    test "$garp_count" -gt 1
    CHECK_RESULT $? 0 0 "GARP for 192.168.111.114 on ${extra_nic} sent ${garp_count} time(s), expected > 1; log tail: $(tail -n 20 /tmp/keepalived_garp.log | tr '\n' '|')"
    LOG_INFO "Finish testcase execution."
}
function post_test() {
    LOG_INFO "start environment cleanup."
    systemctl stop keepalived 2>/dev/null
    pgrep -f keepalived | xargs -r kill -9 2>/dev/null
    DNF_REMOVE 1
    rm -rf /etc/keepalived/ /tmp/keepalived_garp.log
    # keepalived was killed with -9 during run_test, so the VIPs it added stay
    # on the extra NIC unless removed here. Leaving them behind breaks the next
    # case that reuses the same interface.
    if [ -n "${extra_nic}" ]; then
        for vip in 192.168.111.111 192.168.111.112 192.168.111.113 192.168.111.114; do
            cidr=$(ip -o addr show dev "${extra_nic}" | awk -v v="$vip" 'index($4, v "/") == 1 {print $4}')
            [ -n "$cidr" ] && ip addr del "$cidr" dev "${extra_nic}"
        done
        vip_left=$(ip -o addr show dev "${extra_nic}" | grep -cE 'inet 192\.168\.111\.11[1-4]/')
        if [ "${vip_left}" -ne 0 ]; then
            LOG_ERROR "VIPs still on ${extra_nic} after cleanup (count=${vip_left}): $(ip -o addr show dev "${extra_nic}" | tr '\n' '|')"
            exit 1
        fi
    else
        LOG_WARN "Extra NIC unknown, skip VIP cleanup."
    fi
    case "${ORIG_SELINUX_MODE:-}" in
    Enforcing) setenforce 1 ;;
    Permissive) setenforce 0 ;;
    *) LOG_WARN "Original selinux mode unknown, skip selinux restore." ;;
    esac
    if [ "${ORIG_FIREWALLD_ACTIVE}" = "active" ]; then
        systemctl start firewalld || LOG_WARN "Failed to restart firewalld to its original state."
    fi
    LOG_INFO "Finish environment cleanup!"
}
main "$@"
