#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix net-proto W2 18: a 2000-byte DF datagram over a 1500-MTU veth must follow icmp MTU rules
# @TC     : TC-FT-MX-NP-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/netns.sh"

EXECUTE_T=300
NS=ftnp18
HOST_IF=ftnph18
NS_IF=ftnpn18
PORT=18118

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip python3
    netns_up "${NS}" "${HOST_IF}" "${NS_IF}" || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    netns_stop_server
    netns_probe "icmp" "mtu" "${PORT}"
    case_ok=no
    if printf '%s' "${NETNS_EVIDENCE}" | grep -q 'rc=90\|too long'; then
        case_ok=yes
    fi
    assert_eq "case_ok=${case_ok} evidence='${NETNS_EVIDENCE}'" \
        "case_ok=yes" \
        "a 2000-byte DF datagram over a 1500-MTU veth must follow icmp MTU rules"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    netns_stop_server
    netns_down
    rm -f /tmp/ft_np_18_install.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
