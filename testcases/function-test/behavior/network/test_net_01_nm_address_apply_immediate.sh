#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E01: a NetworkManager manual profile takes effect immediately
# @TC     : TC-FT-NET-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
CON=ftnet01
IF=ftnet01
ADDR=192.0.2.11/24

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd nmcli ip systemctl
    snapshot_service NetworkManager
    systemctl start NetworkManager >/dev/null 2>&1
    nmcli con delete "${CON}" >/dev/null 2>&1
    ip link del "${IF}" >/dev/null 2>&1
    # dummy 设备由 NetworkManager 按 profile 创建，不占用物理网卡。
    nmcli con add type dummy ifname "${IF}" con-name "${CON}" \
        ipv4.method manual ipv4.addresses "${ADDR}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    nmcli con up "${CON}" >/tmp/ft_net_01.up 2>&1
    up_rc=$?
    profile_addr=$(nmcli -g ipv4.addresses con show "${CON}" 2>/dev/null)
    live_addr=$(ip -4 -o addr show dev "${IF}" 2>/dev/null | awk '{print $4}')
    LOG_INFO "up_rc=${up_rc} profile_addr='${profile_addr}' live_addr='${live_addr}'"

    assert_eq "up=${up_rc} profile=${profile_addr} live=${live_addr}" \
        "up=0 profile=${ADDR} live=${ADDR}" \
        "manual IPv4 address must be applied to ${IF} as soon as the profile is activated (E01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    nmcli con delete "${CON}" >/dev/null 2>&1
    ip link del "${IF}" >/dev/null 2>&1
    rm -f /tmp/ft_net_01.up
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
