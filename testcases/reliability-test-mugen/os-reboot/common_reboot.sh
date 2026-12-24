#!/usr/bin/bash

# Copyright (c) 2025. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   liujingjing
# @Contact   :   liujingjing25812@163.com
# @Date      :   2025/06/27
# @License   :   Mulan PSL v2
# @Desc      :   Reboot common file
# #############################################
# shellcheck disable=SC2001
source "$OET_PATH/libs/locallibs/common_lib.sh"

function build_env() {
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8
    if [ -z "$NODE2_BMC_IP" ]; then
        echo "BMC_IP not configurable in this environment, Skipping test."
        exit 255
    fi
    DNF_INSTALL "ipmitool OpenIPMI"
    # ifconfig is used for the virtual address below. openRuyi ships it in
    # inetutils, not in net-tools, so assert it here and fail the case instead
    # of installing a package that does not exist or letting the setup silently
    # do nothing. Nothing is installed for it on purpose.
    ifconfig_path=$(command -v ifconfig)
    inetutils_rpmq=$(rpm -q inetutils)
    LOG_INFO "command -v ifconfig: '${ifconfig_path}'"
    LOG_INFO "rpm -q inetutils: ${inetutils_rpmq}"
    if [ -z "${ifconfig_path}" ]; then
        LOG_ERROR "ifconfig not found; the ipmi virtual NIC setup cannot run"
        ((exec_result++))
        LOG_ERROR "${BASH_SOURCE[0]} line ${LINENO}"
    fi
    test_ip=$(echo "$NODE2_BMC_IP" | sed 's/\.[^.]*$//')
    ifconfig "${NODE1_NIC}":1 "${test_ip}".200/24 broadcast 255.255.255.0 up
    modprobe ipmi_watchdog
    modprobe ipmi_poweroff
    modprobe ipmi_devintf
    modprobe ipmi_msghandler
    modprobe ipmi_si
    systemctl restart ipmievd.service
}

function clean_env() {
    export LANG=${OLD_LANG}
    ifconfig "${NODE1_NIC}":1 "${test_ip}".200/24 broadcast 255.255.255.0 down
    DNF_REMOVE "$@"
    modprobe -r ipmi_watchdog
    modprobe -r ipmi_poweroff
    modprobe -r ipmi_devintf
    modprobe -r ipmi_ssif
    modprobe -r ipmi_si
    modprobe -r ipmi_msghandler
}

# Bounded poll until the given node disappears from the network (shutdown/reboot in progress).
# Usage: WAIT_NODE_DOWN <node> [timeout_sec]
# Returns 0 when the node became unreachable before the timeout, 1 when it is still reachable.
#
# Why this helper exists: for the graceful shutdown path (systemctl reboot / halt /
# shutdown / init 6) the time between issuing the command and the NIC actually going
# down routinely exceeds 10 seconds on a virtual machine. The previous pattern was
# "SLEEP_WAIT <fixed> + a single ping", so a machine that had not finished going down
# yet was reported as "the shutdown command took no effect", producing a large number
# of false failures in the os-reboot suite (task 276346). A bounded poll only asks the
# question that matters: was the node ever observed going down?
function WAIT_NODE_DOWN() {
    local node=${1-2}
    local wait_budget=${2-120}
    local ip_var="NODE${node}_IPV4"
    local ip=${!ip_var}
    local deadline waited

    if [ -z "$ip" ]; then
        LOG_ERROR "WAIT_NODE_DOWN: NODE${node}_IPV4 is empty, cannot detect node down."
        return 1
    fi

    # 预算按墙钟秒计，不按轮数：一轮 ping -w 1 + sleep 1 实际约 2s，按轮数计会让
    # "120s 预算"变成 4 分钟（task 227: oe_test_reboot_press 的 up 阶段 40 轮花了
    # 4 分半）。下面 waited 始终是实际用掉的秒数，日志里的 s 与 budget 同单位。
    deadline=$(( $(date +%s) + wait_budget ))
    while [ "$(date +%s)" -lt "${deadline}" ]; do
        if ! ping -c 1 -w 1 "$ip" >/dev/null 2>&1; then
            waited=$(( wait_budget - (deadline - $(date +%s)) ))
            LOG_INFO "Node ${node} (${ip}) became unreachable after ${waited}s, reboot is in progress."
            return 0
        fi
        sleep 1
    done

    LOG_ERROR "Node ${node} (${ip}) is still reachable after the ${wait_budget}s budget, shutdown command took no effect."
    return 1
}

# Bounded wait until the given node accepts a trivial ssh command again.
# Usage: WAIT_NODE_UP <node> [timeout_sec] [reboot_issued]
#   reboot_issued=1 -> two phases: WAIT_NODE_DOWN first (confirm the reboot really happened),
#                      then poll for the node to come back.
#   reboot_issued=0 -> up phase only: wait until the node answers ssh (used before issuing a
#                      reboot, when the node is expected to be up already).
# Returns 0 once the node answers, 1 when a phase times out.
#
# Reachability criterion is the ssh exit status only: SSH_CMD runs
# `ssh -o ConnectTimeout=5 <node> true` (see libs/locallibs/sshcmd.sh). ping is logged for
# context and never decides anything, because an ICMP reply can arrive before sshd is back.
# A down phase timeout means the reboot command did not take effect. That is an ERROR and
# must be reported - never skip it to make the case look green.
function WAIT_NODE_UP() {
    local node=${1-2}
    local wait_budget=${2-300}
    local reboot_issued=${3-0}
    local ip_var="NODE${node}_IPV4"
    local user_var="NODE${node}_USER"
    local pass_var="NODE${node}_PASSWORD"
    local ip=${!ip_var}
    local user=${!user_var}
    local pass=${!pass_var}
    local deadline waited=0

    if [ -z "$ip" ]; then
        LOG_ERROR "WAIT_NODE_UP: NODE${node}_IPV4 is empty, cannot detect node up."
        return 1
    fi

    if [ "$reboot_issued" = "1" ]; then
        WAIT_NODE_DOWN "$node" "$wait_budget"
        if [ $? -ne 0 ]; then
            LOG_ERROR "down phase timed out (node still reachable): the reboot command did not take effect on node ${node} (${ip})."
            return 1
        fi
    fi

    # 同 WAIT_NODE_DOWN：预算按墙钟秒计。一次 SSH_CMD 自带 ConnectTimeout=5，
    # 按轮数计会把 120s 的 up 预算拖成 14 分钟（task 227: 40 轮 = 4 分半）。
    deadline=$(( $(date +%s) + wait_budget ))
    while [ "$(date +%s)" -lt "${deadline}" ]; do
        waited=$(( wait_budget - (deadline - $(date +%s)) ))
        SSH_CMD "true" "$ip" "$pass" "$user" 5 >/dev/null 2>&1
        if [ $? -eq 0 ]; then
            LOG_INFO "Node ${node} (${ip}) answers ssh again after ${waited}s."
            return 0
        fi
        if ping -c 1 -w 1 "$ip" >/dev/null 2>&1; then
            LOG_INFO "Node ${node} (${ip}) still not answering ssh after ${waited}s (ping: reply)."
        else
            LOG_INFO "Node ${node} (${ip}) still not answering ssh after ${waited}s (ping: no reply)."
        fi
        sleep 1
    done

    LOG_ERROR "up phase timed out (node not back after the ${wait_budget}s budget): node ${node} (${ip}) never accepted ssh."
    return 1
}
main "$@"
