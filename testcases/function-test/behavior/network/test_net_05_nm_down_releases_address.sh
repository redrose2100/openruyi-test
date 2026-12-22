#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E01: deactivating a profile removes its address but keeps the profile
# @TC     : TC-FT-NET-05

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
CON=ftnet05
IF=ftnet05
ADDR=192.0.2.15/24

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd nmcli ip
    nmcli con delete "${CON}" >/dev/null 2>&1
    ip link del "${IF}" >/dev/null 2>&1
    nmcli con add type dummy ifname "${IF}" con-name "${CON}" \
        ipv4.method manual ipv4.addresses "${ADDR}" >/dev/null 2>&1
    nmcli con up "${CON}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    nmcli con down "${CON}" >/tmp/ft_net_05.down 2>&1
    down_rc=$?
    nmcli -g ipv4.addresses con show "${CON}" >/dev/null 2>&1
    profile_rc=$?
    live_addr=$(ip -4 -o addr show dev "${IF}" 2>/dev/null | awk '{print $4}')
    live_state=${live_addr:-absent}
    LOG_INFO "down_rc=${down_rc} profile_rc=${profile_rc} live_addr='${live_state}'"

    assert_eq "down=${down_rc} profile=${profile_rc} live=${live_state}" \
        "down=0 profile=0 live=absent" \
        "con down must release the live address while the saved profile remains queryable (E01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    nmcli con delete "${CON}" >/dev/null 2>&1
    ip link del "${IF}" >/dev/null 2>&1
    rm -f /tmp/ft_net_05.down
    LOG_INFO "End to restore the test environment."
}

main "$@"
