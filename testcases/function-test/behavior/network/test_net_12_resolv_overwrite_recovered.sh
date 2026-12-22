#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E03: an overwritten resolv.conf is rewritten by NetworkManager
# @TC     : TC-FT-NET-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
CON=ftnet15
IF=ftnet15
DNS=192.0.2.54
BOGUS=203.0.113.99
TEST_DIR=/tmp/ft_net_15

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
        ipv4.method manual ipv4.addresses 192.0.2.15/24 ipv4.dns "${DNS}" \
        ipv4.ignore-auto-dns yes >/dev/null 2>&1
    nmcli con up "${CON}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'nameserver %s\n' "${BOGUS}" >/etc/resolv.conf
    systemctl restart NetworkManager >/tmp/ft_net_15.restart 2>&1
    restart_rc=$?
    recovered="no"
    for _try in $(seq 1 20); do
        if grep -qE "^nameserver[[:space:]]+${DNS}$" /etc/resolv.conf 2>/dev/null; then
            recovered="yes"
            break
        fi
        sleep 1
    done
    bogus_left=$(grep -cE "^nameserver[[:space:]]+${BOGUS}$" /etc/resolv.conf 2>/dev/null)
    LOG_INFO "restart_rc=${restart_rc} recovered=${recovered} bogus_lines=${bogus_left}"

    assert_eq "restart=${restart_rc} recovered=${recovered} bogus=${bogus_left}" \
        "restart=0 recovered=yes bogus=0" \
        "NetworkManager must rewrite /etc/resolv.conf from the profile after it was overwritten (E03)"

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
