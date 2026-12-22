#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E03: the profile DNS server is written into /etc/resolv.conf
# @TC     : TC-FT-NET-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
CON=ftnet14
IF=ftnet14
DNS=192.0.2.53
TEST_DIR=/tmp/ft_net_14

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd nmcli ip systemctl
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    cp -a /etc/resolv.conf "${TEST_DIR}/resolv.conf.bak" || exit 1
    snapshot_service NetworkManager
    systemctl start NetworkManager >/dev/null 2>&1
    nmcli con delete "${CON}" >/dev/null 2>&1
    ip link del "${IF}" >/dev/null 2>&1
    nmcli con add type dummy ifname "${IF}" con-name "${CON}" \
        ipv4.method manual ipv4.addresses 192.0.2.14/24 ipv4.dns "${DNS}" \
        ipv4.ignore-auto-dns yes >/dev/null 2>&1
    nmcli con up "${CON}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    nameserver_count=$(grep -cE "^nameserver[[:space:]]+${DNS}$" /etc/resolv.conf 2>/dev/null)
    resolv_content=$(tr '\n' '|' </etc/resolv.conf 2>/dev/null)
    LOG_INFO "nameserver_count=${nameserver_count} resolv.conf='${resolv_content}'"

    assert_eq "nameserver_${DNS}=${nameserver_count}" \
        "nameserver_${DNS}=1" \
        "activating a profile with ipv4.dns=${DNS} must write that nameserver into /etc/resolv.conf (E03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    nmcli con delete "${CON}" >/dev/null 2>&1
    ip link del "${IF}" >/dev/null 2>&1
    if [ -f "${TEST_DIR}/resolv.conf.bak" ] || [ -L "${TEST_DIR}/resolv.conf.bak" ]; then
        cp -a "${TEST_DIR}/resolv.conf.bak" /etc/resolv.conf
    fi
    rm -rf "${TEST_DIR}"
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
