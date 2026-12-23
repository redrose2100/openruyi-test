#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   nftables accept/drop rules verified from a peer namespace
# @TC        :   TC-TR-0010-05
# @Upstream  :   testcases/functional/network/TC-TR-0010-05.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_network_nft"
NS="ruyi-nft-ns"
VETH_HOST="ruyi-nft0"
VETH_NS="ruyi-nft1"
IP_HOST="192.0.2.1"
IP_NS="192.0.2.2"
PORT_OPEN=8899
PORT_CLOSED=8898

function http_code() {
    python3 - "$1" <<'PY'
import sys
import urllib.request
try:
    with urllib.request.urlopen(sys.argv[1], timeout=3) as resp:
        print(resp.status)
except Exception:
    print("000")
PY
}

# 只判"该端口在本 netns 里处于 LISTEN"。按 ss 的 Local Address:Port 列取最后一段端口号
# 精确比较，不依赖列宽/空格排版：旧的 `grep ":PORT "` 在 ss 列宽或输出格式变化时恒假。
function port_listening() {
    local port=$1
    ip netns exec "${NS}" ss -ltn >"${TEST_DIR}/listen.log" 2>&1
    awk -v port="${port}" '
        {
            n = split($4, a, ":")
            if (n > 1 && a[n] == port) { found = 1; exit }
        }
        END { exit(found ? 0 : 1) }
    ' "${TEST_DIR}/listen.log"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "nftables iproute2 python3"
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    ip netns del "${NS}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: nft is available and the baseline ruleset is recorded.
    nft --version >"${TEST_DIR}/version.log" 2>&1
    version_rc=$?
    nft list ruleset >"${TEST_DIR}/baseline.rules" 2>&1
    baseline_rc=$?
    # `-s`（非 `-f`）：重定向会无条件建出空文件，只有非空才说明这次 listing 真的有内容。
    test "${version_rc}" -eq 0 && grep -qi "nftables" "${TEST_DIR}/version.log" &&
        test "${baseline_rc}" -eq 0 && test -s "${TEST_DIR}/baseline.rules"
    CHECK_RESULT $? 0 0 "nft/baseline failed: version=${version_rc} baseline=${baseline_rc}: $(cat "${TEST_DIR}/version.log")"

    # Expected result 2: the namespace/veth pair is up and both HTTP ports listen.
    ip netns add "${NS}" &&
        ip link add "${VETH_HOST}" type veth peer name "${VETH_NS}" &&
        ip link set "${VETH_NS}" netns "${NS}" &&
        ip addr add "${IP_HOST}/24" dev "${VETH_HOST}" &&
        ip link set "${VETH_HOST}" up &&
        ip netns exec "${NS}" ip addr add "${IP_NS}/24" dev "${VETH_NS}" &&
        ip netns exec "${NS}" ip link set lo up &&
        ip netns exec "${NS}" ip link set "${VETH_NS}" up
    setup_rc=$?
    ip netns exec "${NS}" python3 -m http.server "${PORT_OPEN}" --bind "${IP_NS}" \
        >"${TEST_DIR}/http-open.log" 2>&1 &
    open_pid=$!
    ip netns exec "${NS}" python3 -m http.server "${PORT_CLOSED}" --bind "${IP_NS}" \
        >"${TEST_DIR}/http-closed.log" 2>&1 &
    closed_pid=$!
    # 有界轮询而不是"睡固定时长再 ss 一次"：179 曾在 python 绑定端口前采样到只有表头的
    # ss 输出，记下 listen=1，而紧接着的 HTTP 请求返回 200/200。两个本地 http.server
    # 3 秒内就起来，60 次 1 秒尝试是宽裕上限，尝试次数把"起得慢"和"根本没起来"分开。
    listen_rc=1
    attempt=0
    if [ "${setup_rc}" -eq 0 ]; then
        listening=0
        while [ "${attempt}" -lt 60 ]; do
            attempt=$((attempt + 1))
            listening=0
            port_listening "${PORT_OPEN}" && listening=$((listening + 1))
            port_listening "${PORT_CLOSED}" && listening=$((listening + 1))
            LOG_INFO "attempt=${attempt} listening=${listening}/2"
            [ "${listening}" -eq 2 ] && break
            sleep 1
        done
        [ "${listening}" -eq 2 ] && listen_rc=0
    fi
    if [ "${listen_rc}" -eq 0 ]; then
        LOG_INFO "listeners ready after ${attempt} attempt(s)"
    else
        LOG_INFO "listeners not ready after ${attempt} attempt(s)"
        LOG_ERROR "ss -ltn: $(cat "${TEST_DIR}/listen.log")"
        LOG_ERROR "http-open.log: $(cat "${TEST_DIR}/http-open.log")"
        LOG_ERROR "http-closed.log: $(cat "${TEST_DIR}/http-closed.log")"
    fi
    test "${setup_rc}" -eq 0 && test "${listen_rc}" -eq 0
    CHECK_RESULT $? 0 0 "namespace/setup failed: setup=${setup_rc} listen=${listen_rc} attempts=${attempt} listen.log=$(cat "${TEST_DIR}/listen.log") http-open.log=$(cat "${TEST_DIR}/http-open.log") http-closed.log=$(cat "${TEST_DIR}/http-closed.log")"

    # Expected result 3: without rules both ports return 200.
    code_open=$(http_code "http://${IP_NS}:${PORT_OPEN}/")
    code_closed=$(http_code "http://${IP_NS}:${PORT_CLOSED}/")
    test "${code_open}" = "200" && test "${code_closed}" = "200"
    CHECK_RESULT $? 0 0 "baseline HTTP codes wrong: ${code_open}/${code_closed}"

    # Expected result 4: policy drop with a single accept for 8899 is installed.
    ip netns exec "${NS}" nft add table inet filter
    table_rc=$?
    ip netns exec "${NS}" nft 'add chain inet filter input { type filter hook input priority 0; policy drop; }'
    chain_rc=$?
    ip netns exec "${NS}" nft add rule inet filter input tcp dport "${PORT_OPEN}" accept
    rule_rc=$?
    ip netns exec "${NS}" nft list ruleset >"${TEST_DIR}/rules.log" 2>&1
    test "${table_rc}" -eq 0 && test "${chain_rc}" -eq 0 && test "${rule_rc}" -eq 0 &&
        grep -q "policy drop" "${TEST_DIR}/rules.log" &&
        grep -qE "tcp dport ${PORT_OPEN} accept" "${TEST_DIR}/rules.log"
    CHECK_RESULT $? 0 0 "nft rule installation mismatch: table=${table_rc} chain=${chain_rc} rule=${rule_rc}: $(cat "${TEST_DIR}/rules.log")"

    # Expected result 5a: the accepted port still returns 200.
    code_open=$(http_code "http://${IP_NS}:${PORT_OPEN}/")
    test "${code_open}" = "200"
    CHECK_RESULT $? 0 0 "accepted port ${PORT_OPEN} returned ${code_open}"

    # Expected result 5b: the non-accepted port is blocked.
    code_closed=$(http_code "http://${IP_NS}:${PORT_CLOSED}/")
    test "${code_closed}" = "000"
    CHECK_RESULT $? 0 0 "non-accepted port ${PORT_CLOSED} returned ${code_closed}"

    # Expected result 5c: flushing the accept rule blocks 8899 immediately.
    ip netns exec "${NS}" nft flush chain inet filter input
    flush_rc=$?
    code_open=$(http_code "http://${IP_NS}:${PORT_OPEN}/")
    test "${flush_rc}" -eq 0 && test "${code_open}" = "000"
    CHECK_RESULT $? 0 0 "port ${PORT_OPEN} still reachable after flush: rc=${flush_rc} code=${code_open}"

    # Expected result 6: namespace/veth are gone and the host ruleset matches the baseline.
    kill "${open_pid}" "${closed_pid}" 2>/dev/null
    ip netns del "${NS}"
    ip link show "${VETH_HOST}" >"${TEST_DIR}/veth-after.log" 2>&1
    veth_rc=$?
    # after 的 listing 同样要判 rc 与非空：nft 整体失效时 before/after 是同一段报错文本，
    # 只比 diff 会让"宿主 ruleset 未变"恒真。
    nft list ruleset >"${TEST_DIR}/after.rules" 2>&1
    after_rules_rc=$?
    test -s "${TEST_DIR}/after.rules" &&
        diff -q "${TEST_DIR}/baseline.rules" "${TEST_DIR}/after.rules" >"${TEST_DIR}/rules.diff" 2>&1
    rules_rc=$?
    test "${veth_rc}" -ne 0 && test "${after_rules_rc}" -eq 0 && test "${rules_rc}" -eq 0
    CHECK_RESULT $? 0 0 "cleanup mismatch: veth_rc=${veth_rc} after_rules_rc=${after_rules_rc} rules_diff=${rules_rc}: $(cat "${TEST_DIR}/rules.diff")"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VETH_HOST}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
