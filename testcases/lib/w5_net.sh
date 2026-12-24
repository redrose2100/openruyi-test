#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   net-cc 套件夹具：veth/dummy 设备、netns 组合、ping 与 socket 探针。
#
# 地址一律用 RFC5737 文档网段（192.0.2.0/24、2001:db8::/32），不路由到外站。
# 设备与命名空间在 post_test 无条件拆掉，残留会导致后续用例同名冲突。
# #############################################

source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"
source "${OET_PATH}/testcases/lib/w5_common.sh"
source "${OET_PATH}/testcases/lib/netns.sh"

W5_SOCK="${OET_PATH}/testcases/lib/w5_sock.py"
W5_LINKS=()
W5_NAMESPACES=()

# w5_veth_pair <suffix>：建一对都 up 的 veth，名字放 W5_V1/W5_V2。
function w5_veth_pair() {
    local tag=$1
    W5_V1="w5v${tag}a"
    W5_V2="w5v${tag}b"
    ip link del "${W5_V1}" >/dev/null 2>&1
    ip link del "${W5_V2}" >/dev/null 2>&1
    if ! ip link add "${W5_V1}" type veth peer name "${W5_V2}" 2>"${TEST_DIR}/veth.err"; then
        LOG_ERROR "Precondition failed: ip link add ${W5_V1} veth ${W5_V2} failed: $(w5_evidence "${TEST_DIR}/veth.err")"
        exit 1
    fi
    W5_LINKS+=("${W5_V1}")
    ip link set "${W5_V1}" up
    ip link set "${W5_V2}" up
    LOG_INFO "w5_veth_pair: ${W5_V1} <-> ${W5_V2}"
    return 0
}

# w5_ns_add <name>：只建空命名空间（默认只有 lo，且是 down）。
function w5_ns_add() {
    local name=$1
    ip netns del "${name}" >/dev/null 2>&1
    if ! ip netns add "${name}" 2>"${TEST_DIR}/netns.err"; then
        LOG_ERROR "Precondition failed: ip netns add ${name} failed: $(w5_evidence "${TEST_DIR}/netns.err")"
        exit 1
    fi
    W5_NAMESPACES+=("${name}")
    LOG_INFO "w5_ns_add: ${name}"
    return 0
}

# 把已存在的设备塞进命名空间（veth 的另一端）。
function w5_link_into_ns() {
    local link=$1 ns=$2
    ip link set "${link}" netns "${ns}" || {
        LOG_ERROR "Precondition failed: ip link set ${link} netns ${ns} failed"
        exit 1
    }
    return 0
}

function w5_link_down() {
    local link
    for link in "${W5_LINKS[@]}"; do
        ip link del "${link}" >/dev/null 2>&1
    done
    W5_LINKS=()
    return 0
}

function w5_ns_down() {
    local name
    for name in "${W5_NAMESPACES[@]}"; do
        ip netns del "${name}" >/dev/null 2>&1
    done
    W5_NAMESPACES=()
    netns_down
    return 0
}

# w5_ping <family> <target> [iface]：结果码放 W5_PING_RC，输出放 W5_PING_OUT。
function w5_ping() {
    local family=$1 target=$2
    if [ "${family}" = "6" ]; then
        W5_PING_OUT=$(ping -6 -c 2 -W 2 "${target}" 2>&1)
    else
        W5_PING_OUT=$(ping -c 2 -W 2 "${target}" 2>&1)
    fi
    W5_PING_RC=$?
    LOG_INFO "w5_ping -${family} ${target} rc=${W5_PING_RC} output='$(printf '%s' "${W5_PING_OUT}" | tr '\n' '|' | head -c 300)'"
    return "${W5_PING_RC}"
}

# 等一条 IPv6 地址从 tentative 变成可用（DAD 完成），找不到地址返回 1。
function w5_wait_v6_ready() {
    local iface=$1 addr=$2 tries=${3-100} state
    while [ "${tries}" -gt 0 ]; do
        state=$(ip -6 addr show dev "${iface}" 2>/dev/null | grep -F -- "${addr}" | grep -oE 'tentative|deprecated|dadfailed' | head -n 1)
        if [ -z "${state}" ] && ip -6 addr show dev "${iface}" 2>/dev/null | grep -Fq -- "${addr}"; then
            return 0
        fi
        sleep 0.1
        tries=$((tries - 1))
    done
    return 1
}
