#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E01: autoconnect brings the manual profile back after NM restart
# @TC     : TC-FT-NET-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
CON=ftnet03
IF=ftnet03
ADDR=192.0.2.13/24

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd nmcli ip systemctl
    snapshot_service NetworkManager
    systemctl start NetworkManager >/dev/null 2>&1
    nmcli con delete "${CON}" >/dev/null 2>&1
    ip link del "${IF}" >/dev/null 2>&1
    nmcli con add type dummy ifname "${IF}" con-name "${CON}" \
        ipv4.method manual ipv4.addresses "${ADDR}" \
        connection.autoconnect yes >/dev/null 2>&1
    nmcli con up "${CON}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl restart NetworkManager >/tmp/ft_net_03.restart 2>&1
    restart_rc=$?
    live_addr=""
    for _try in $(seq 1 30); do
        live_addr=$(ip -4 -o addr show dev "${IF}" 2>/dev/null | awk '{print $4}')
        [ "${live_addr}" = "${ADDR}" ] && break
        sleep 1
    done
    profile_addr=$(nmcli -g ipv4.addresses con show "${CON}" 2>/dev/null)
    LOG_INFO "restart_rc=${restart_rc} profile_addr='${profile_addr}' live_addr='${live_addr}'"

    assert_eq "restart=${restart_rc} profile=${profile_addr} live=${live_addr}" \
        "restart=0 profile=${ADDR} live=${ADDR}" \
        "autoconnect must restore the manual IPv4 profile after systemctl restart NetworkManager (E01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    nmcli con delete "${CON}" >/dev/null 2>&1
    ip link del "${IF}" >/dev/null 2>&1
    rm -f /tmp/ft_net_03.restart
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
