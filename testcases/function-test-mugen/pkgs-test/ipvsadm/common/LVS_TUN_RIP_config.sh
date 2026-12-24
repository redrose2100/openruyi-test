#!/usr/bin/bash

# start/stop 会改 arp_* 与 rp_filter，改之前必须存原值，stop 按原值恢复
# （"改系统状态必须 pre 存 post 恢复"，不能写死回 1/0）。
STATE=/tmp/LVS_TUN_RIP_config.state
SYSCTL_KEYS="conf/lo/arp_ignore conf/lo/arp_announce conf/all/arp_ignore conf/all/arp_announce
conf/all/rp_filter conf/default/rp_filter conf/ipvs_eth/rp_filter conf/tunl0/rp_filter"

function save_sysctl() {
    local key
    : >"${STATE}"
    for key in ${SYSCTL_KEYS}; do
        printf '%s=%s\n' "${key}" "$(sysctl -n "net.ipv4.${key}" 2>/dev/null)" >>"${STATE}"
    done
}

function restore_sysctl() {
    local key saved failed=0
    for key in ${SYSCTL_KEYS}; do
        saved=$(sed -n "s|^${key}=||p" "${STATE}" 2>/dev/null | head -n 1)
        if [ -z "${saved}" ]; then
            echo "WARN: no saved value for net.ipv4.${key}, leaving it untouched"
            continue
        fi
        sysctl -w "net.ipv4.${key}=${saved}" >/dev/null || {
            echo "WARN: failed to restore net.ipv4.${key}=${saved}"
            failed=1
        }
    done
    return "${failed}"
}

# 清理 start 分支已建立的半边状态：start 由 P_SSH_CMD 远端调用，
# exit 只结束本脚本，外层用例与 post_test 的 stop 分支仍会执行；
# 这里显式清掉 start 自己建的东西，确保"用例失败但环境干净"。
function cleanup_partial_setup() {
    ip route del ipvs_vip/32 dev tunl0 2>/dev/null || true
    ip addr del ipvs_vip/32 dev tunl0 2>/dev/null || true
}

case "$1" in
start)
    echo "reparing for Real Server"
    save_sysctl
    echo "1" >/proc/sys/net/ipv4/conf/lo/arp_ignore
    echo "2" >/proc/sys/net/ipv4/conf/lo/arp_announce
    echo "1" >/proc/sys/net/ipv4/conf/all/arp_ignore
    echo "2" >/proc/sys/net/ipv4/conf/all/arp_announce
    # net-tools 在 openRuyi 不存在（仓库无 net-tools spec），装它会让整条
    # dnf 事务失败、httpd 也装不上；route 已换成 iproute2。
    dnf -y install httpd
    systemctl start httpd
    systemctl stop firewalld
    lsmod | grep ipip || modprobe ipip
    # tunl0 由 modprobe ipip 创建后是 DOWN 的，直接加路由会报
    # "Error: Device for nexthop is not up"；先拉起设备并校验 UP 标志。
    ip link set dev tunl0 up
    ip link show dev tunl0 | grep -qw UP || {
        echo "SETUP FAILED: tunl0 is not UP: $(ip link show dev tunl0 2>&1)"
        cleanup_partial_setup
        exit 1
    }
    # VIP 必须绑成 /32：VIP 取自 node1 管理网段（10.0.0.0/24），绑 /24 到 tunl0
    # 会给 RS 的管理网段再插一条 connected 路由，RS 到 node1/node3/客户端的
    # 回包全部被灌进隧道（227 的 8 个 TUN 用例就是这个形态整体失联）。
    ip addr add dev tunl0 ipvs_vip/32 || {
        echo "SETUP FAILED: cannot add VIP on tunl0"
        cleanup_partial_setup
        exit 1
    }
    ip route replace ipvs_vip/32 dev tunl0
    ip route get ipvs_vip | grep -q "dev tunl0" || {
        echo "SETUP FAILED: no tunl0 route for ipvs_vip: $(ip route get ipvs_vip 2>&1)"
        ip route show
        cleanup_partial_setup
        exit 1
    }
    sleep 5
    sysctl -a | grep rp_filter
    sleep 5
    sysctl -w net.ipv4.conf.all.rp_filter=0
    sysctl -w net.ipv4.conf.default.rp_filter=0
    sysctl -w net.ipv4.conf.ipvs_eth.rp_filter=0
    sysctl -w net.ipv4.conf.tunl0.rp_filter=0
    server1=serveripvs_ip
    echo "$server1" >/var/www/html/index.html
    check_http=$(curl localhost)
    if [ "${check_http}" != "$server1" ]; then
        echo "RS FAILED: curl localhost returned '${check_http}', expected '${server1}'"
        cleanup_partial_setup
        exit 1
    fi
    echo "RS server1 environment is ready."
    ;;
stop)
    ip route del ipvs_vip/32 dev tunl0 2>/dev/null || true
    ip addr del ipvs_vip/32 dev tunl0 2>/dev/null || echo "WARN: VIP is not on tunl0, nothing to delete"
    sleep 5
    sysctl -a | grep rp_filter
    sleep 10
    restore_sysctl
    sleep 2
    modprobe -r ipip
    rm -rf /var/www/html/index.html /tmp/LVS_TUN_RIP_config.sh "${STATE}"
    dnf -y remove httpd
    systemctl start firewalld
    systemctl stop httpd
    ;;
*)
    echo "Usage: LVS_TUN_RIP_config.sh {start|stop}"
    exit 1
    ;;
esac
