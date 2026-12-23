#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix net-proto W2 21: an iptables OUTPUT drop must block raw traffic and removal must restore it
# @TC     : TC-FT-MX-NP-21

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/netns.sh"

EXECUTE_T=300
NS=ftnp21
HOST_IF=ftnph21
NS_IF=ftnpn21
PORT=18121

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip python3
    if ! command -v iptables >/dev/null 2>&1; then
        DNF_INSTALL iptables >/tmp/ft_np_21_install.log 2>&1 || {
            LOG_ERROR "Precondition failed: iptables is not installable: $(tail -n 3 /tmp/ft_np_21_install.log | tr '\n' '|')"
            exit 1
        }
    fi
    netns_up "${NS}" "${HOST_IF}" "${NS_IF}" || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    netns_stop_server
    netns_probe "raw" "firewall" "${PORT}"
    cap=$(grep -E '^Cap(Inh|Prm|Eff|Bnd)' /proc/self/status | tr '\n' ' ')
    raw_err=$(python3 -c 'import socket; socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_RAW).close()' 2>&1)
    raw_ok=no
    [ -z "${raw_err}" ] && raw_ok=yes
    assert_eq "raw_ok=${raw_ok} cap='${cap}' raw_err='${raw_err}'" \
        "raw_ok=yes" \
        "SOCK_RAW in the raw family requires CAP_NET_RAW; /proc/self/status Cap* is the capability evidence"
    case_ok=no
    if printf '%s' "${NETNS_EVIDENCE}" | grep -q 'blocked=yes' &&
        printf '%s' "${NETNS_EVIDENCE}" | grep -q 'allowed_rc0=yes'; then
        case_ok=yes
    fi
    assert_eq "case_ok=${case_ok} evidence='${NETNS_EVIDENCE}'" \
        "case_ok=yes" \
        "an iptables OUTPUT drop must block raw traffic and removal must restore it"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    netns_stop_server
    netns_down
    rm -f /tmp/ft_np_21_install.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
