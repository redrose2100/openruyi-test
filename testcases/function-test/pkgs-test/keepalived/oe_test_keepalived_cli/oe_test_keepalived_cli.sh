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
# @Author    :   doraemon2020
# @Contact   :   xcl_job@163.com
# @Date      :   2020/10/30
# @License   :   Mulan PSL v2
# @Desc      :   command test - keepalived
# ############################################
# shellcheck disable=SC1091

source ./common_lib.sh

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "keepalived procps firewalld openssh-clients rsyslog selinux-tools"
    # firewalld/selinux are only changed for the duration of this run;
    # post_test restores the state recorded here.
    ORIG_FIREWALLD_ACTIVE=$(systemctl is-active firewalld 2>/dev/null)
    ORIG_SELINUX_MODE=$(getenforce 2>/dev/null)
    systemctl stop firewalld
    setenforce 0
    net_card=${NODE1_NIC}
    remote_net_card=${NODE2_NIC}
    keepalived_ip=$(RANDOM_IP)
    mkdir -p /etc/keepalived
    cp -rf keepalived.conf /etc/keepalived/
    sed -i "s/TEST_VIP/${keepalived_ip}/g" /etc/keepalived/keepalived.conf
    sed -i "s/TEST_NETCARD/${net_card}/g" /etc/keepalived/keepalived.conf
    systemctl start keepalived
    SSH_CMD "dnf -y install keepalived;
    systemctl is-active firewalld 2>/dev/null > /tmp/keepalived_fw_state.node2 || true;
    command -v getenforce >/dev/null 2>&1 && getenforce 2>/dev/null > /tmp/keepalived_se_state.node2;
    systemctl stop firewalld 2>/dev/null || true;
    command -v setenforce >/dev/null 2>&1 && setenforce 0 || true;" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    # SSH_SCP 以非 root 用户写入，先落到 /tmp，再由 SSH_CMD（sudo）拷入 /etc。
    SSH_SCP /etc/keepalived/keepalived.conf "${NODE2_USER}"@"${NODE2_IPV4}":/tmp/keepalived.conf "${NODE2_PASSWORD}"
    SSH_CMD "mkdir -p /etc/keepalived && cp -f /tmp/keepalived.conf /etc/keepalived/keepalived.conf" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "sed -i 's/MASTER/BACKUP/g' /etc/keepalived/keepalived.conf;
    sed -i 's/TEST_NETCARD/${remote_net_card}/g' /etc/keepalived/keepalived.conf;
    sed -i 's/priority\ 150/priority\ 100/g' /etc/keepalived/keepalived.conf;
    sed -i 's/router_id\ n1/router_id\ n2/g' /etc/keepalived/keepalived.conf;
    systemctl start keepalived;" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SLEEP_WAIT 5
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start executing testcase."
    time=1
    checkip_flag=1
    while ((time <= 6)); do
        SLEEP_WAIT 10
        if ip addr show | grep "${keepalived_ip}"; then
            checkip_flag=0
            break
        fi
        ((time = time + 1))
    done
    CHECK_RESULT ${checkip_flag}
    systemctl stop keepalived
    mkdir -p /tmp/keepalived/
    cp -rf /etc/keepalived/keepalived.conf /tmp/keepalived/
    SSH_CMD "systemctl stop keepalived;sleep 1;
    mkdir -p /tmp/keepalived/;
    cp -rf /etc/keepalived/keepalived.conf /tmp/keepalived/;
    " "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    keepalived -D -f /tmp/keepalived/keepalived.conf
    SSH_CMD "sed -i 's/TEST_VIP//g' /tmp/keepalived/keepalived.conf
    keepalived -D -f /tmp/keepalived/keepalived.conf" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SLEEP_WAIT 20
    ip addr show | grep "${keepalived_ip}"
    CHECK_RESULT $?
    kill -9 "$(pgrep -f "keepalived -D")"
    SSH_CMD "kill -9 \$(pgrep -f 'keepalived -D')" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    keepalived -P
    CHECK_RESULT $?
    grep 'Starting VRRP child process, pid' /var/log/messages
    kill -9 "$(pgrep -f "keepalived -P")"
    echo "local0.*    /var/log/keepalived.log" >>/etc/rsyslog.conf
    systemctl restart rsyslog
    CHECK_RESULT $?
    keepalived -D -d -S 0
    CHECK_RESULT $?
    SLEEP_WAIT 5
    test -s /var/log/keepalived.log
    CHECK_RESULT $?
    kill -9 "$(pgrep -f "keepalived -D")"
    SLEEP_WAIT 2
    # agentx is optional: openRuyi's keepalived build has no -x/SNMP support.
    if keepalived --help 2>&1 | grep -qiE "agentx|snmp" && command -v snmpd >/dev/null 2>&1; then
        mkdir -p /etc/snmp
        echo "master agentx" >>/etc/snmp/snmpd.conf
        systemctl restart snmpd
        keepalived -D -x
        SLEEP_WAIT 2
        grep -oE "NET-SNMP version .*" /var/log/messages
        CHECK_RESULT $? 0 0 "SNMP agentx integration failed"
    else
        LOG_WARN "keepalived SNMP/agentx support or net-snmp is unavailable, skip"
    fi
    md5_value=$(SSH_CMD "
    dnf install nginx -y;
    systemctl start nginx;
    genhash -s ${NODE2_IPV4} -p 80 -u /index.html;
    " "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" | grep "MD5SUM" | awk '{print$3}' | tr -d "\r")
    test "${md5_value}" = "$(genhash -s "${NODE2_IPV4}" -p 80 -u /index.html | awk '{print$3}')"
    CHECK_RESULT $?
    genhash -h 2>&1 | grep -i "Usage"
    CHECK_RESULT $?
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    systemctl stop snmpd 2>/dev/null || true
    [ -f /etc/snmp/snmpd.conf ] && sed -i "/master agentx/d" /etc/snmp/snmpd.conf
    pgrep -f keepalived.conf | xargs -r kill -9 2>/dev/null || true
    pgrep -f "keepalived -P" | xargs -r kill -9 2>/dev/null || true
    [ -f /etc/rsyslog.conf ] && sed -i "/keepalived.log/d" /etc/rsyslog.conf
    DNF_REMOVE "$@"
    # only drop package-owned files when the package is really gone
    rpm -q keepalived >/dev/null 2>&1 || rm -rf /etc/keepalived
    rm -rf /var/log/keepalived* /tmp/keepalived
    ip addr del "${keepalived_ip}"/24 dev "${net_card}" 2>/dev/null || true
    SSH_CMD "
    kill -9 \$(pgrep -f 'keepalived -D') 2>/dev/null || true;
    kill -9 \$(pgrep -f 'keepalived -P') 2>/dev/null || true;
    dnf remove -y keepalived nginx;
    rpm -q keepalived >/dev/null 2>&1 || rm -rf /etc/keepalived;
    rm -rf /var/log/keepalived*  /tmp/keepalived/;
    ip addr del ${keepalived_ip}/24 dev ${net_card} 2>/dev/null || true" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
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
    LOG_INFO "Finish environment cleanup!"
}

main "$@"

