#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix net-proto W2 03: an iptables OUTPUT drop must block tcp traffic and removal must restore it
# @TC     : TC-FT-MX-NP-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/netns.sh"

EXECUTE_T=300
NS=ftnp03
HOST_IF=ftnph03
NS_IF=ftnpn03
PORT=18103

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip python3
    if ! command -v iptables >/dev/null 2>&1; then
        DNF_INSTALL iptables >/tmp/ft_np_03_install.log 2>&1 || {
            LOG_ERROR "Precondition failed: iptables is not installable: $(tail -n 3 /tmp/ft_np_03_install.log | tr '\n' '|')"
            exit 1
        }
    fi
    netns_up "${NS}" "${HOST_IF}" "${NS_IF}" || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    netns_stop_server
    netns_probe "tcp" "firewall" "${PORT}"
    case_ok=no
    if blocked_rc=$(printf '%s' "${NETNS_EVIDENCE}" | sed -n 's/.*blocked_rc=\([0-9]*\).*/\1/p')
    allowed_rc=$(printf '%s' "${NETNS_EVIDENCE}" | sed -n 's/.*allowed_rc=\([0-9]*\).*/\1/p')
    [ -n "${blocked_rc}" ] && [ "${blocked_rc}" -ne 0 ] && [ "${allowed_rc:-1}" -eq 0 ]; then
        case_ok=yes
    fi
    assert_eq "case_ok=${case_ok} evidence='${NETNS_EVIDENCE}'" \
        "case_ok=yes" \
        "an iptables OUTPUT drop must block tcp traffic and removal must restore it"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    netns_stop_server
    netns_down
    rm -f /tmp/ft_np_03_install.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
