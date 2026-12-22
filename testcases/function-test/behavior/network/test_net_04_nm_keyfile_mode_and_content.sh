#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E01: the on-disk keyfile is 0600 and holds the configured address
# @TC     : TC-FT-NET-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
CON=ftnet04
IF=ftnet04
ADDR=192.0.2.14/24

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

    keyfile=$(grep -rl -- "^id=${CON}$" /etc/NetworkManager/system-connections 2>/dev/null | head -n 1)
    mode="missing"
    has_addr="no"
    if [ -n "${keyfile}" ]; then
        mode=$(stat -c '%a' "${keyfile}" 2>/dev/null)
        grep -Fq "address1=${ADDR}" "${keyfile}" && has_addr="yes"
    fi
    LOG_INFO "keyfile='${keyfile}' mode='${mode}' address_present=${has_addr}"

    assert_eq "mode=${mode} address=${has_addr}" \
        "mode=600 address=yes" \
        "keyfile for ${CON} must be mode 0600 and contain address1=${ADDR} (E01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    nmcli con delete "${CON}" >/dev/null 2>&1
    ip link del "${IF}" >/dev/null 2>&1
    LOG_INFO "End to restore the test environment."
}

main "$@"
