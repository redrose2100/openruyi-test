#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E05: a VLAN sub-interface records the configured VID in /proc/net/vlan
# @TC     : TC-FT-NET-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
BASE=ftv26
VLAN="${BASE}.100"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip
    ip link del "${VLAN}" >/dev/null 2>&1
    ip link del "${BASE}" >/dev/null 2>&1
    ip link add "${BASE}" type dummy || exit 1
    ip link set "${BASE}" up
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip link add link "${BASE}" name "${VLAN}" type vlan id 100 >/tmp/ft_net_26.add 2>&1
    add_rc=$?
    ip link set "${VLAN}" up
    proc_line=$(grep -E "^${VLAN}[[:space:]]" /proc/net/vlan/config 2>/dev/null | head -n 1)
    LOG_INFO "add_rc=${add_rc} proc_line='${proc_line}'"

    case "${proc_line}" in
    *"| 100"*|*" 100"*) vid_ok="yes" ;;
    *) vid_ok="no" ;;
    esac
    assert_eq "add=${add_rc} vid_100=${vid_ok}" \
        "add=0 vid_100=yes" \
        "VLAN ${VLAN} must exist in /proc/net/vlan/config with VID 100 (E05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip link del "${VLAN}" >/dev/null 2>&1
    ip link del "${BASE}" >/dev/null 2>&1
    rm -f /tmp/ft_net_26.add
    LOG_INFO "End to restore the test environment."
}

main "$@"
