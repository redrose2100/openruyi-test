#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E01: a manual IPv4 profile survives a NetworkManager reload
# @TC     : TC-FT-NET-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
CON=ftnet02
IF=ftnet02
ADDR=192.0.2.12/24

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd nmcli ip systemctl
    snapshot_service NetworkManager
    systemctl start NetworkManager >/dev/null 2>&1
    nmcli con delete "${CON}" >/dev/null 2>&1
    ip link del "${IF}" >/dev/null 2>&1
    nmcli con add type dummy ifname "${IF}" con-name "${CON}" \
        ipv4.method manual ipv4.addresses "${ADDR}" >/dev/null 2>&1
    nmcli con up "${CON}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl reload NetworkManager >/tmp/ft_net_02.reload 2>&1
    reload_rc=$?
    # reload 后配置要重新下发，给 NM 一个有限的收敛窗口。
    for _try in 1 2 3 4 5 6 7 8 9 10; do
        live_addr=$(ip -4 -o addr show dev "${IF}" 2>/dev/null | awk '{print $4}')
        [ "${live_addr}" = "${ADDR}" ] && break
        sleep 1
    done
    profile_addr=$(nmcli -g ipv4.addresses con show "${CON}" 2>/dev/null)
    LOG_INFO "reload_rc=${reload_rc} profile_addr='${profile_addr}' live_addr='${live_addr}'"

    assert_eq "reload=${reload_rc} profile=${profile_addr} live=${live_addr}" \
        "reload=0 profile=${ADDR} live=${ADDR}" \
        "profile and live IPv4 address must survive systemctl reload NetworkManager (E01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    nmcli con delete "${CON}" >/dev/null 2>&1
    ip link del "${IF}" >/dev/null 2>&1
    rm -f /tmp/ft_net_02.reload
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
