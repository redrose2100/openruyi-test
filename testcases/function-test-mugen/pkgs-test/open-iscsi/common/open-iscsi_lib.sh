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
#@Author    	:   doraemon2020
#@Contact   	:   xcl_job@163.com
#@Date      	:   2020-12-5
#@License   	:   Mulan PSL v2
#@Desc      	:   Open-iscsi Public function
#####################################
source "${OET_PATH}"/libs/locallibs/common_lib.sh
function TARGET_CONF() {
    unused_disk=$(TEST_DISK 2)
    unused_disk=$(echo "$unused_disk" | cut -d " " -f 1)
    test_disk=/dev/"$unused_disk"1
    LOCAL_MAC=$(cat /sys/class/net/"${NODE1_NIC}"/address)
    # The old line was `dnf install targetcli net-tools -y;` inside this ';'
    # chain: net-tools does not exist in openRuyi and the install rc was
    # swallowed, so a failed install still looked green. Install targetcli on
    # its own and assert its rc with the raw output.
    targetcli_out=$(SSH_CMD "dnf install targetcli -y" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" 2>&1)
    targetcli_rc=$?
    LOG_INFO "dnf install targetcli on node 2 (rc=${targetcli_rc}):"
    printf '%s\n' "${targetcli_out}" | sed 's/^/    /'
    CHECK_RESULT "${targetcli_rc}" 0 0 "Failed to install targetcli on node 2"
    # The install rc alone cannot tell "Nothing to do" from a real install: the
    # case needs the binary on node 2, not a successful dnf run.
    SSH_CMD "command -v targetcli" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "targetcli not present on node 2 after dnf install"
    SSH_CMD "
    systemctl stop firewalld;
    systemctl start target;
    " "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_SCP ./common/target_config.json "${NODE2_USER}"@"${NODE2_IPV4}":/etc/target/saveconfig.json "${NODE2_PASSWORD}"
    SLEEP_WAIT 2
    SSH_CMD "
    sed -i 's|DISK_NAME|${test_disk}|g' /etc/target/saveconfig.json;
    sed -i 's/IP_ADDRESS/${NODE2_IPV4}/g' /etc/target/saveconfig.json;
    systemctl restart target;
    netstat -tulnp|grep 3260;
    " "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    sed -i "s/InitiatorName=.*$/InitiatorName=iqn.2020-08.com.example:client/g" /etc/iscsi/initiatorname.iscsi
    systemctl restart iscsid
    SLEEP_WAIT 2
    systemctl status iscsid | grep -i "running" || exit 1
    cp -r /etc/iscsi/ifaces/iface.example /etc/iscsi/ifaces/iface."${NODE1_NIC}"
    echo "iface.transport_name = tcp
iface.initiatorname = iqn.2020-08.com.example:client
iface.net_ifacename = ${NODE1_NIC}
iface.hwaddress = ${LOCAL_MAC}
iface.ipaddress = ${NODE1_IPV4}
iface.bootproto = static" >/etc/iscsi/ifaces/iface."${NODE1_NIC}"
}
