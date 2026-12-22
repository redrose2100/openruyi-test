#!/usr/bin/bash

# 清理 start 分支已建立的半边状态：start 由 P_SSH_CMD 远端调用，
# exit 只结束本脚本，外层用例与 post_test 的 stop 分支仍会执行；
# 这里显式清掉 start 自己建的东西，确保"用例失败但环境干净"。
cleanup_partial_setup() {
    ip route del ipvs_vip/32 dev tunl0 2>/dev/null || true
    ip addr del ipvs_vip/24 dev tunl0 2>/dev/null || true
}

case "$1" in
start)
    echo "reparing for Real Server"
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
    ip addr add dev tunl0 ipvs_vip/24
    ip route add ipvs_vip/32 dev tunl0
    ip route get ipvs_vip | grep -q "dev tunl0" || {
        echo "SETUP FAILED: no tunl0 route for ipvs_vip"
        ip route show
        cleanup_partial_setup
        exit 1
    }
    sleep 5
    sysctl -a | grep rp_filter
    sleep 5
    sysctl -w net.ipv4.conf.all.rp_filter=0
    sysctl -w net.ipv4.conf.default.rp_filter=0
    sysctl -w net.ipv4.conf.eth_use.rp_filter=0
    sysctl -w net.ipv4.conf.tunl0.rp_filter=0
    server1=serveripvs_ip
    echo "$server1" >/var/www/html/index.html
    check_http=$(curl localhost)
    if [ "${check_http}" = "$server1" ]; then
        echo "RS server1 environment is ready."
    else
        echo "RS server1 curl localhost is  error."
    fi
    ;;
stop)
    echo "0" >/proc/sys/net/ipv4/conf/lo/arp_ignore
    echo "0" >/proc/sys/net/ipv4/conf/lo/arp_announce
    echo "0" >/proc/sys/net/ipv4/conf/all/arp_ignore
    echo "0" >/proc/sys/net/ipv4/conf/all/arp_announce
    ip route del ipvs_vip/32 dev tunl0 2>/dev/null || true
    ip addr del  dev tunl0 ipvs_vip/24
    sleep 5
    sysctl -a | grep rp_filter
    sleep 10
    sysctl -w net.ipv4.conf.all.rp_filter=1
    sysctl -w net.ipv4.conf.default.rp_filter=1
    sysctl -w net.ipv4.conf.eth_use.rp_filter=1
    sysctl -w net.ipv4.conf.tunl0.rp_filter=1
    sleep 2
    modprobe -r ipip
    rm -rf /var/www/html/index.html /tmp/LVS_TUN_RIP_config.sh
    dnf -y remove httpd
    systemctl start firewalld
    systemctl stop httpd
    ;;
*)
    echo "Usage: LVS_DR_RIP_config.sh {start|stop}"
    exit 1
    ;;
esac
