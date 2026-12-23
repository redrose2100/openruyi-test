#!/usr/bin/bash
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# #############################################
# @Desc : matrix 单机网络用例的隔离环境：一个 netns + 一对 veth。
#
# 用法（不要用命令替换，变量在子 shell 里会丢）：
#   source "${OET_PATH}/testcases/lib/netns.sh"
#   netns_up ftnp01 ftnph01 ftnpn01
#   ip netns exec "${NS}" python3 ...          # ${NS}/${HOST_IF}/${NS_IF}/${HOST_IP}/${NS_IP}
#   netns_down
#
# 地址固定 192.0.2.1/24 (host) 与 192.0.2.2/24 (netns)：RFC5737 文档网段，
# 不路由到外站；netns 之间互相隔离，不会与物理网卡冲突。
# #############################################

NS=""
HOST_IF=""
NS_IF=""
HOST_IP=192.0.2.1
NS_IP=192.0.2.2
NETSOCK="${OET_PATH}/testcases/lib/netsock.py"

function netns_up() {
    NS=$1
    HOST_IF=$2
    NS_IF=$3
    # 先清同名残留，但不要调用 netns_down：它会把刚赋值的 NS/HOST_IF 清空。
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${HOST_IF}" >/dev/null 2>&1
    ip netns add "${NS}" 2>/tmp/"${NS}".netns || {
        LOG_ERROR "netns_up: ip netns add ${NS} failed: $(tr '\n' '|' </tmp/"${NS}".netns)"
        return 1
    }
    ip link add "${HOST_IF}" type veth peer name "${NS_IF}" || {
        LOG_ERROR "netns_up: ip link add ${HOST_IF} veth ${NS_IF} failed"
        return 1
    }
    ip link set "${NS_IF}" netns "${NS}" || return 1
    ip addr add "${HOST_IP}/24" dev "${HOST_IF}" || return 1
    ip link set "${HOST_IF}" up || return 1
    ip -n "${NS}" addr add "${NS_IP}/24" dev "${NS_IF}" || return 1
    ip -n "${NS}" link set "${NS_IF}" up || return 1
    ip -n "${NS}" link set lo up || return 1
    return 0
}

function netns_down() {
    [ -n "${NS}" ] && ip netns del "${NS}" >/dev/null 2>&1
    [ -n "${HOST_IF}" ] && ip link del "${HOST_IF}" >/dev/null 2>&1
    NS=""
    HOST_IF=""
    NS_IF=""
    rm -f /tmp/ftmatrix_*.netns /tmp/ftmatrix_*.ready /tmp/ftmatrix_*.out
    return 0
}

# netns_probe <family> <scenario> <port>：把探针结果写到 NETNS_EVIDENCE 与 NETNS_RC。
function netns_probe() {
    local family=$1 scenario=$2 port=$3 output
    local -a argv
    case "${scenario}" in
    connect)
        if [ "${family}" = tcp ]; then
            python3 "${NETSOCK}" tcp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready \
                >/tmp/ftmatrix_srv.out 2>&1 &
            SRV_PID=$!
            for _try in $(seq 1 100); do
                [ -f /tmp/ftmatrix_srv.ready ] && break
                sleep 0.1
            done
            output=$(python3 "${NETSOCK}" tcp-client "${HOST_IP}" "${port}" "ft-np-${family}" 2>&1)
        elif [ "${family}" = udp ]; then
            python3 "${NETSOCK}" udp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready \
                >/tmp/ftmatrix_srv.out 2>&1 &
            SRV_PID=$!
            for _try in $(seq 1 100); do
                [ -f /tmp/ftmatrix_srv.ready ] && break
                sleep 0.1
            done
            output=$(python3 "${NETSOCK}" udp-client "${HOST_IP}" "${port}" "ft-np-${family}" 2>&1)
        elif [ "${family}" = icmp ]; then
            output=$(python3 "${NETSOCK}" icmp-echo "${HOST_IP}" 64 2>&1)
        else
            python3 "${NETSOCK}" udp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready \
                >/tmp/ftmatrix_srv.out 2>&1 &
            SRV_PID=$!
            for _try in $(seq 1 100); do
                [ -f /tmp/ftmatrix_srv.ready ] && break
                sleep 0.1
            done
            output=$(python3 "${NETSOCK}" raw-roundtrip "${HOST_IP}" "${port}" "ft-np-raw" 2>&1)
        fi
        ;;
    conflict)
        if [ "${family}" = raw ]; then
            python3 "${NETSOCK}" udp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready \
                >/tmp/ftmatrix_srv.out 2>&1 &
            SRV_PID=$!
            for _try in $(seq 1 100); do
                [ -f /tmp/ftmatrix_srv.ready ] && break
                sleep 0.1
            done
            output=$(python3 "${NETSOCK}" raw-two-sockets "${HOST_IP}" "${port}" "ft-np-raw" 2>&1)
        else
            output=$(python3 "${NETSOCK}" bind-twice "${family}" "${HOST_IP}" "${port}" 2>&1)
        fi
        ;;
    firewall)
        if [ "${family}" = icmp ]; then
            ip netns exec "${NS}" iptables -w -A OUTPUT -d "${HOST_IP}" -p icmp --icmp-type echo-request -j DROP >/tmp/ftmatrix_fw.out 2>&1
            output=$(ip netns exec "${NS}" python3 "${NETSOCK}" icmp-echo "${HOST_IP}" 64 2>&1)
            blocked=no
            printf '%s' "${output}" | grep -q 'rc=1\|rc=2' && blocked=yes
            ip netns exec "${NS}" iptables -w -D OUTPUT -d "${HOST_IP}" -p icmp --icmp-type echo-request -j DROP >/dev/null 2>&1
            allowed=$(ip netns exec "${NS}" python3 "${NETSOCK}" icmp-echo "${HOST_IP}" 64 2>&1)
            allowed_yes=no
            printf '%s' "${allowed}" | grep -q 'rc=0' && allowed_yes=yes
            output="blocked=${blocked} blocked_raw='${output}' allowed_rc0=${allowed_yes} allowed_raw='${allowed}'"
            NETNS_RC=0
            NETNS_EVIDENCE=${output}
            return 0
        fi
        if [ "${family}" = raw ]; then
            python3 "${NETSOCK}" udp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready \
                >/tmp/ftmatrix_srv.out 2>&1 &
            SRV_PID=$!
            for _try in $(seq 1 100); do
                [ -f /tmp/ftmatrix_srv.ready ] && break
                sleep 0.1
            done
            ip netns exec "${NS}" iptables -w -A OUTPUT -d "${HOST_IP}" -p udp --dport "${port}" -j DROP >/tmp/ftmatrix_fw.out 2>&1
            output=$(ip netns exec "${NS}" timeout 5 python3 "${NETSOCK}" raw-roundtrip "${HOST_IP}" "${port}" "blocked" 2>&1)
            blocked=yes
            printf '%s' "${output}" | grep -q 'rc=0' && blocked=no
            ip netns exec "${NS}" iptables -w -D OUTPUT -d "${HOST_IP}" -p udp --dport "${port}" -j DROP >/dev/null 2>&1
            allowed=$(ip netns exec "${NS}" python3 "${NETSOCK}" raw-roundtrip "${HOST_IP}" "${port}" "allowed" 2>&1)
            allowed_yes=no
            printf '%s' "${allowed}" | grep -q 'rc=0' && allowed_yes=yes
            output="blocked=${blocked} blocked_raw='${output}' allowed_rc0=${allowed_yes} allowed_raw='${allowed}'"
            NETNS_RC=0
            NETNS_EVIDENCE=${output}
            return 0
        fi
        if [ "${family}" = tcp ]; then
            python3 "${NETSOCK}" tcp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready \
                >/tmp/ftmatrix_srv.out 2>&1 &
            SRV_PID=$!
            for _try in $(seq 1 100); do
                [ -f /tmp/ftmatrix_srv.ready ] && break
                sleep 0.1
            done
            ip netns exec "${NS}" iptables -w -A OUTPUT -d "${HOST_IP}" -p tcp --dport "${port}" -j DROP >/tmp/ftmatrix_fw.out 2>&1
            blocked=$(ip netns exec "${NS}" timeout 5 bash -c "exec 3<>/dev/tcp/${HOST_IP}/${port}" >/dev/null 2>&1; printf '%s' "$?")
            ip netns exec "${NS}" iptables -w -D OUTPUT -d "${HOST_IP}" -p tcp --dport "${port}" -j DROP >/dev/null 2>&1
            allowed=$(ip netns exec "${NS}" timeout 5 bash -c "exec 3<>/dev/tcp/${HOST_IP}/${port}" >/dev/null 2>&1; printf '%s' "$?")
            output="blocked_rc=${blocked} allowed_rc=${allowed}"
            NETNS_EVIDENCE=${output}
            NETNS_RC=0
            return 0
        fi
        python3 "${NETSOCK}" udp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready \
            >/tmp/ftmatrix_srv.out 2>&1 &
        SRV_PID=$!
        for _try in $(seq 1 100); do
            [ -f /tmp/ftmatrix_srv.ready ] && break
            sleep 0.1
        done
        ip netns exec "${NS}" iptables -w -A OUTPUT -d "${HOST_IP}" -p udp --dport "${port}" -j DROP >/tmp/ftmatrix_fw.out 2>&1
        blocked=$(ip netns exec "${NS}" timeout 5 python3 "${NETSOCK}" udp-client "${HOST_IP}" "${port}" "blocked" 2>&1 | tr '\n' '|')
        ip netns exec "${NS}" iptables -w -D OUTPUT -d "${HOST_IP}" -p udp --dport "${port}" -j DROP >/dev/null 2>&1
        allowed=$(ip netns exec "${NS}" timeout 5 python3 "${NETSOCK}" udp-client "${HOST_IP}" "${port}" "allowed" 2>&1 | tr '\n' '|')
        output="blocked='${blocked}' allowed='${allowed}'"
        ;;
    reuseaddr)
        if [ "${family}" = raw ]; then
            python3 "${NETSOCK}" udp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready \
                >/tmp/ftmatrix_srv.out 2>&1 &
            SRV_PID=$!
            for _try in $(seq 1 100); do
                [ -f /tmp/ftmatrix_srv.ready ] && break
                sleep 0.1
            done
            output=$(python3 "${NETSOCK}" raw-two-sockets "${HOST_IP}" "${port}" "ft-np-raw" 2>&1)
        else
            output=$(python3 "${NETSOCK}" bind-twice "${family}" "${HOST_IP}" "${port}" 2>&1)
        fi
        ;;
    halfclose)
        if [ "${family}" = tcp ]; then
            python3 "${NETSOCK}" tcp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready halfclose \
                >/tmp/ftmatrix_srv.out 2>&1 &
            SRV_PID=$!
            for _try in $(seq 1 100); do
                [ -f /tmp/ftmatrix_srv.ready ] && break
                sleep 0.1
            done
        elif [ "${family}" = udp ]; then
            python3 "${NETSOCK}" udp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready \
                >/tmp/ftmatrix_srv.out 2>&1 &
            SRV_PID=$!
            for _try in $(seq 1 100); do
                [ -f /tmp/ftmatrix_srv.ready ] && break
                sleep 0.1
            done
        fi
        output=$(ip netns exec "${NS}" python3 "${NETSOCK}" shutdown-probe "${family}" "${HOST_IP}" "${port}" 2>&1)
        ;;
    mtu)
        ip link set "${HOST_IF}" mtu 1500 >/dev/null 2>&1
        ip -n "${NS}" link set "${NS_IF}" mtu 1500 >/dev/null 2>&1
        if [ "${family}" = tcp ] || [ "${family}" = udp ]; then
            if [ "${family}" = tcp ]; then
                python3 "${NETSOCK}" tcp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready \
                    >/tmp/ftmatrix_srv.out 2>&1 &
            else
                python3 "${NETSOCK}" udp-server "${HOST_IP}" "${port}" /tmp/ftmatrix_srv.ready \
                    >/tmp/ftmatrix_srv.out 2>&1 &
            fi
            SRV_PID=$!
            for _try in $(seq 1 100); do
                [ -f /tmp/ftmatrix_srv.ready ] && break
                sleep 0.1
            done
        fi
        output=$(ip netns exec "${NS}" python3 "${NETSOCK}" mtu-probe "${family}" "${HOST_IP}" "${port}" 2000 2>&1)
        ;;
    *)
        output="unknown scenario=${scenario}"
        ;;
    esac
    NETNS_EVIDENCE=$(printf '%s' "${output}" | tr '\n' '|')
    NETNS_RC=0
    return 0
}

function netns_stop_server() {
    if [ -n "${SRV_PID:-}" ]; then
        kill "${SRV_PID}" >/dev/null 2>&1
        wait "${SRV_PID}" 2>/dev/null
        SRV_PID=""
    fi
    return 0
}
