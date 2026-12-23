#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix net-proto W2 14: an already-bound icmp endpoint must reject a second exclusive bind
# @TC     : TC-FT-MX-NP-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/netns.sh"

EXECUTE_T=180
NS=ftnp14
HOST_IF=ftnph14
NS_IF=ftnpn14
PORT=18114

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
    netns_probe "icmp" "conflict" "${PORT}"
    case_ok=no
    if printf '%s' "${NETNS_EVIDENCE}" | grep -q 'first_rc=0' &&
        printf '%s' "${NETNS_EVIDENCE}" | grep -q 'second_rc=98'; then
        case_ok=yes
    fi
    assert_eq "case_ok=${case_ok} evidence='${NETNS_EVIDENCE}'" \
        "case_ok=yes" \
        "an already-bound icmp endpoint must reject a second exclusive bind"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    netns_stop_server
    netns_down
    rm -f /tmp/ft_np_14_install.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
