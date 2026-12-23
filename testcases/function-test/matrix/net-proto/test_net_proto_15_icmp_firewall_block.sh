#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix net-proto W2 15: an iptables OUTPUT drop must block icmp traffic and removal must restore it
# @TC     : TC-FT-MX-NP-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/netns.sh"

EXECUTE_T=300
NS=ftnp15
HOST_IF=ftnph15
NS_IF=ftnpn15
PORT=18115

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip python3
    if ! command -v iptables >/dev/null 2>&1; then
        DNF_INSTALL iptables >/tmp/ft_np_15_install.log 2>&1 || {
            LOG_ERROR "Precondition failed: iptables is not installable: $(tail -n 3 /tmp/ft_np_15_install.log | tr '\n' '|')"
            exit 1
        }
    fi
    netns_up "${NS}" "${HOST_IF}" "${NS_IF}" || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    netns_stop_server
    netns_probe "icmp" "firewall" "${PORT}"
    case_ok=no
    if printf '%s' "${NETNS_EVIDENCE}" | grep -q 'blocked=yes' &&
        printf '%s' "${NETNS_EVIDENCE}" | grep -q 'allowed_rc0=yes'; then
        case_ok=yes
    fi
    assert_eq "case_ok=${case_ok} evidence='${NETNS_EVIDENCE}'" \
        "case_ok=yes" \
        "an iptables OUTPUT drop must block icmp traffic and removal must restore it"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    netns_stop_server
    netns_down
    rm -f /tmp/ft_np_15_install.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
