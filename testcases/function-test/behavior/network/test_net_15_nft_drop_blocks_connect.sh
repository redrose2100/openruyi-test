#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E04: an nftables drop rule really blocks and releases a TCP connection
# @TC     : TC-FT-NET-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
NS=ftnet20
VH=ftf20h
VN=ftf20n
PORT=18080
TEST_DIR=/tmp/ft_net_20

function probe_port() {
    ip netns exec "${NS}" timeout 3 bash -c "exec 3<>/dev/tcp/192.0.2.61/${PORT}" >/dev/null 2>&1
    printf '%s' "$?"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip python3
    command -v nft >/dev/null 2>&1 || DNF_INSTALL nftables
    # 本用例只验证 nftables 语义；先停 firewalld，避免默认 zone 把 18080 也挡掉。
    snapshot_service firewalld
    systemctl stop firewalld >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    nft delete table inet ftn20 >/dev/null 2>&1
    ip netns add "${NS}" 2>/tmp/ft_net_20.netns || fixture_skip no_netns_support "ip netns add failed"
    ip link add "${VH}" type veth peer name "${VN}" || exit 1
    ip link set "${VN}" netns "${NS}"
    ip addr add 192.0.2.61/24 dev "${VH}"
    ip link set "${VH}" up
    ip -n "${NS}" addr add 192.0.2.62/24 dev "${VN}"
    ip -n "${NS}" link set "${VN}" up
    ip -n "${NS}" link set lo up
    python3 -m http.server "${PORT}" --bind 192.0.2.61 --directory "${TEST_DIR}" >"${TEST_DIR}/server.log" 2>&1 &
    SRV_PID=$!
    for _try in $(seq 1 20); do
        probe_port | grep -qx 0 && break
        sleep 1
    done
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    nft add table inet ftn20 || exit 1
    nft 'add chain inet ftn20 input { type filter hook input priority -10; policy accept; }' || exit 1
    nft add rule inet ftn20 input ip saddr 192.0.2.62 tcp dport "${PORT}" drop || exit 1
    blocked_rc=$(probe_port)
    nft flush chain inet ftn20 input || exit 1
    allowed_rc=$(probe_port)
    LOG_INFO "blocked_rc=${blocked_rc} allowed_rc=${allowed_rc}"

    blocked=no
    allowed=no
    [ "${blocked_rc}" -ne 0 ] && blocked=yes
    [ "${allowed_rc}" -eq 0 ] && allowed=yes
    assert_eq "blocked=${blocked} allowed_after_flush=${allowed}" \
        "blocked=yes allowed_after_flush=yes" \
        "nftables drop rule for 192.0.2.62:${PORT} must block the TCP connect and release it after flush (E04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${SRV_PID:-}" ]; then
        kill "${SRV_PID}" >/dev/null 2>&1
    fi
    nft delete table inet ftn20 >/dev/null 2>&1
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
