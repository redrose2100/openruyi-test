#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E04: a permanent accept rule survives reload; removing it closes the port
# @TC     : TC-FT-NET-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=300
NS=ftnet23
VH=ftf23h
VN=ftf23n
ZONE=ftfw23
PORT=18083
RULE="rule family=\"ipv4\" source address=\"192.0.2.62/32\" port port=\"${PORT}\" protocol=\"tcp\" accept"
TEST_DIR=/tmp/ft_net_23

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
    firewall-cmd --permanent --zone="${ZONE}" --set-target=DROP >/dev/null 2>&1
    firewall-cmd --reload >/dev/null 2>&1 || exit 1
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    ip netns add "${NS}" 2>/tmp/ft_net_23.netns || fixture_skip no_netns_support "ip netns add failed"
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
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sleep 1
    baseline_rc=$(probe_port)
    firewall-cmd --permanent --zone="${ZONE}" --add-rich-rule="${RULE}" >/dev/null 2>&1
    firewall-cmd --reload >/dev/null 2>&1
    bind_iface
    sleep 1
    allowed_rc=$(probe_port)
    rule_permanent=$(firewall-cmd --permanent --zone="${ZONE}" --query-rich-rule="${RULE}" >/dev/null 2>&1 && printf yes || printf no)
    firewall-cmd --permanent --zone="${ZONE}" --remove-rich-rule="${RULE}" >/dev/null 2>&1
    firewall-cmd --reload >/dev/null 2>&1
    bind_iface
    sleep 1
    closed_rc=$(probe_port)
    LOG_INFO "baseline_rc=${baseline_rc} allowed_rc=${allowed_rc} permanent=${rule_permanent} closed_rc=${closed_rc}"

    baseline=no
    allowed=no
    closed=no
    [ "${baseline_rc}" -ne 0 ] && baseline=yes
    [ "${allowed_rc}" -eq 0 ] && allowed=yes
    [ "${closed_rc}" -ne 0 ] && closed=yes
    assert_eq "baseline_blocked=${baseline} rule_allows=${allowed} permanent=${rule_permanent} removed_blocks=${closed}" \
        "baseline_blocked=yes rule_allows=yes permanent=yes removed_blocks=yes" \
        "permanent firewalld rule must survive reload and its removal must close ${PORT} again (E04)"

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
