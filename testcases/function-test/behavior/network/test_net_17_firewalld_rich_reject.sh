#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E04: a firewalld rich reject rule blocks the source and its removal restores it
# @TC     : TC-FT-NET-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=300
NS=ftnet22
VH=ftf22h
VN=ftf22n
ZONE=ftfw22
PORT=18082
TEST_DIR=/tmp/ft_net_22

function probe_port() {
    ip netns exec "${NS}" timeout 3 bash -c "exec 3<>/dev/tcp/192.0.2.61/${PORT}" >/dev/null 2>&1
    printf '%s' "$?"
}

function bind_iface() {
    firewall-cmd --zone="${ZONE}" --change-interface="${VH}" >/dev/null 2>&1 ||
        firewall-cmd --zone="${ZONE}" --add-interface="${VH}" >/dev/null 2>&1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip python3
    command -v firewall-cmd >/dev/null 2>&1 || DNF_INSTALL firewalld
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    snapshot_service firewalld
    FIREWALLD_START 60 || exit 1
    firewall-cmd --permanent --delete-zone="${ZONE}" >/dev/null 2>&1
    firewall-cmd --permanent --new-zone="${ZONE}" >/dev/null 2>&1 || exit 1
    firewall-cmd --permanent --zone="${ZONE}" --set-target=ACCEPT >/dev/null 2>&1
    firewall-cmd --reload >/dev/null 2>&1 || exit 1
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    ip netns add "${NS}" 2>/tmp/ft_net_22.netns || fixture_skip no_netns_support "ip netns add failed"
    ip link add "${VH}" type veth peer name "${VN}" || exit 1
    ip link set "${VN}" netns "${NS}"
    ip addr add 192.0.2.61/24 dev "${VH}"
    ip link set "${VH}" up
    ip -n "${NS}" addr add 192.0.2.62/24 dev "${VN}"
    ip -n "${NS}" link set "${VN}" up
    ip -n "${NS}" link set lo up
    bind_iface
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

    baseline_rc=$(probe_port)
    firewall-cmd --permanent --zone="${ZONE}" \
        --add-rich-rule="rule family=\"ipv4\" source address=\"192.0.2.62/32\" port port=\"${PORT}\" protocol=\"tcp\" reject" >/dev/null 2>&1
    firewall-cmd --reload >/dev/null 2>&1
    bind_iface
    sleep 1
    rejected_rc=$(probe_port)
    firewall-cmd --permanent --zone="${ZONE}" \
        --remove-rich-rule="rule family=\"ipv4\" source address=\"192.0.2.62/32\" port port=\"${PORT}\" protocol=\"tcp\" reject" >/dev/null 2>&1
    firewall-cmd --reload >/dev/null 2>&1
    bind_iface
    sleep 1
    reopened_rc=$(probe_port)
    LOG_INFO "baseline_rc=${baseline_rc} rejected_rc=${rejected_rc} reopened_rc=${reopened_rc}"

    baseline=no
    rejected=no
    reopened=no
    [ "${baseline_rc}" -eq 0 ] && baseline=yes
    [ "${rejected_rc}" -ne 0 ] && rejected=yes
    [ "${reopened_rc}" -eq 0 ] && reopened=yes
    assert_eq "baseline=${baseline} rejected=${rejected} reopened=${reopened}" \
        "baseline=yes rejected=yes reopened=yes" \
        "rich reject rule must block 192.0.2.62:${PORT} and its removal must allow it again (E04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${SRV_PID:-}" ]; then
        kill "${SRV_PID}" >/dev/null 2>&1
    fi
    firewall-cmd --permanent --delete-zone="${ZONE}" >/dev/null 2>&1
    firewall-cmd --reload >/dev/null 2>&1
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
