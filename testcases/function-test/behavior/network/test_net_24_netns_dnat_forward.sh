#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E05: DNAT forwards 127.0.0.1:18086 into the namespace and returns a response
# @TC     : TC-FT-NET-24

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
NS=ftnet34
VH=ftv34h
VN=ftv34n
HPORT=18086
NPORT=18086
TEST_DIR=/tmp/ft_net_34

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip python3
    command -v nft >/dev/null 2>&1 || DNF_INSTALL nftables
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    nft delete table ip ftn34 >/dev/null 2>&1
    ip netns add "${NS}" 2>/tmp/ft_net_34.netns || fixture_skip no_netns_support "ip netns add failed"
    ip link add "${VH}" type veth peer name "${VN}" || exit 1
    ip link set "${VN}" netns "${NS}"
    ip addr add 192.0.2.1/24 dev "${VH}"
    ip link set "${VH}" up
    ip -n "${NS}" addr add 192.0.2.2/24 dev "${VN}"
    ip -n "${NS}" link set "${VN}" up
    ip -n "${NS}" link set lo up
    ip netns exec "${NS}" python3 -m http.server "${NPORT}" --bind 0.0.0.0 --directory "${TEST_DIR}" >"${TEST_DIR}/server.log" 2>&1 &
    SRV_PID=$!
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    nft add table ip ftn34 || exit 1
    nft 'add chain ip ftn34 out { type nat hook output priority -100; }' || exit 1
    nft add rule ip ftn34 out ip daddr 127.0.0.1 tcp dport "${HPORT}" dnat to 192.0.2.2:"${NPORT}" || exit 1
    sleep 1
    response=$(timeout 5 bash -c "exec 3<>/dev/tcp/127.0.0.1/${HPORT}; printf 'GET / HTTP/1.0\r\n\r\n' >&3; head -c 64 <&3" 2>/dev/null)
    LOG_INFO "response='${response}'"

    case "${response}" in
    *"200 OK"*|*"HTTP/1.0"*) forwarded="yes" ;;
    *) forwarded="no" ;;
    esac
    assert_eq "dnat_response=${forwarded}" \
        "dnat_response=yes" \
        "DNAT to 192.0.2.2:${NPORT} must return an HTTP response to 127.0.0.1:${HPORT} (E05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${SRV_PID:-}" ]; then
        kill "${SRV_PID}" >/dev/null 2>&1
    fi
    nft delete table ip ftn34 >/dev/null 2>&1
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
