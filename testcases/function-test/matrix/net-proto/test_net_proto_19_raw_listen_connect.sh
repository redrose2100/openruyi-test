#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix net-proto W2 19: listen and round-trip payload over raw
# @TC     : TC-FT-MX-NP-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/netns.sh"

EXECUTE_T=180
NS=ftnp19
HOST_IF=ftnph19
NS_IF=ftnpn19
PORT=18119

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
    netns_probe "raw" "connect" "${PORT}"
    cap=$(grep -E '^Cap(Inh|Prm|Eff|Bnd)' /proc/self/status | tr '\n' ' ')
    raw_err=$(python3 -c 'import socket; socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_RAW).close()' 2>&1)
    raw_ok=no
    [ -z "${raw_err}" ] && raw_ok=yes
    assert_eq "raw_ok=${raw_ok} cap='${cap}' raw_err='${raw_err}'" \
        "raw_ok=yes" \
        "SOCK_RAW in the raw family requires CAP_NET_RAW; /proc/self/status Cap* is the capability evidence"
    case_ok=no
    if printf '%s' "${NETNS_EVIDENCE}" | grep -q 'rc=0 sockets=1 replies=[0-9]'; then
        case_ok=yes
    fi
    assert_eq "case_ok=${case_ok} evidence='${NETNS_EVIDENCE}'" \
        "case_ok=yes" \
        "listen and round-trip payload over raw"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    netns_stop_server
    netns_down
    rm -f /tmp/ft_np_19_install.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
