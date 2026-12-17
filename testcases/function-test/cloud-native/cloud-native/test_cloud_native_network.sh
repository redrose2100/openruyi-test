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
# @Date      :  2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   podman container network address, routing, DNS, connectivity and isolation
# @TC        :   TC-TR-0023-03
# @Upstream  :   testcases/functional/cloud-native/TC-TR-0023-03.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_cloud_native_network"
# 镜像选型依据：alpine 是 riscv64 可达的最小基础镜像；容器内需要 ip/ping，故用 apk add
# 安装 iproute2/iputils 后 podman commit 出本用例专用的本地工具镜像。
BASE_IMAGE="docker.io/library/alpine:3.21"
TOOLS_IMAGE="localhost/ruyi-cn03-tools:1"
BUILD_NAME="ruyi-cn03-build"
NET1="ruyi-cn03-net1"
NET2="ruyi-cn03-net2"
NET4="ruyi-cn03-net4"
NET5="ruyi-cn03-net5"
C1="ruyi-cn03-c1"
C2="ruyi-cn03-c2"
C3="ruyi-cn03-c3"
C4="ruyi-cn03-c4"
C5="ruyi-cn03-c5"

function cleanup_all() {
    podman rm -f "${C1}" "${C2}" "${C3}" "${C4}" "${C5}" "${BUILD_NAME}" >/dev/null 2>&1
    podman network rm -f "${NET1}" "${NET2}" "${NET4}" "${NET5}" >/dev/null 2>&1
    podman rmi -f "${TOOLS_IMAGE}" >/dev/null 2>&1
    podman rmi -f "${BASE_IMAGE}" >/dev/null 2>&1
}

function container_status() {
    podman inspect -f '{{.State.Status}}' "$1" 2>/dev/null
}

function container_ip() {
    podman inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$1" 2>/dev/null
}

function ping_case() {
    # usage: ping_case <container> <target>; sets PING_RC and PING_LOSS
    local log="${TEST_DIR}/ping-${1}-$(echo "$2" | tr -c 'A-Za-z0-9' '_').log"
    podman exec "$1" ping -c 3 -W 2 "$2" >"${log}" 2>&1
    PING_RC=$?
    PING_LOSS=$(grep -oE '[0-9]+% packet loss' "${log}" | head -n 1 | awk '{print $1}')
    PING_LOG="${log}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    DNF_INSTALL "podman"
    podman version >"${TEST_DIR}/version.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "podman 不可用：$(cat "${TEST_DIR}/version.log")"
        exit 1
    fi
    trap cleanup_all EXIT

    timeout 300 podman pull "${BASE_IMAGE}" >"${TEST_DIR}/pull.log" 2>&1
    pull_pre_rc=$?
    LOG_INFO "podman pull ${BASE_IMAGE} rc=${pull_pre_rc}; output tail: $(tail -n 5 "${TEST_DIR}/pull.log" | tr '\n' ' | ')"
    if [ "${pull_pre_rc}" -ne 0 ] || ! podman image exists "${BASE_IMAGE}"; then
        LOG_ERROR "基础镜像拉取失败（网络或 registry）：rc=${pull_pre_rc} tail=$(tail -n 20 "${TEST_DIR}/pull.log")"
        exit 1
    fi

    timeout 300 podman run --name "${BUILD_NAME}" "${BASE_IMAGE}" \
        sh -c 'apk add --no-cache iproute2 iputils netcat-openbsd' >"${TEST_DIR}/apk.log" 2>&1
    apk_rc=$?
    LOG_INFO "apk add iproute2 iputils netcat-openbsd rc=${apk_rc}; output tail: $(tail -n 5 "${TEST_DIR}/apk.log" | tr '\n' ' | ')"
    podman commit "${BUILD_NAME}" "${TOOLS_IMAGE}" >"${TEST_DIR}/commit.log" 2>&1
    commit_rc=$?
    LOG_INFO "podman commit rc=${commit_rc}; output tail: $(tail -n 5 "${TEST_DIR}/commit.log" | tr '\n' ' | ')"
    if [ "${apk_rc}" -ne 0 ] || [ "${commit_rc}" -ne 0 ]; then
        LOG_ERROR "构造网络工具镜像失败：apk_rc=${apk_rc} commit_rc=${commit_rc} apk_tail=$(tail -n 20 "${TEST_DIR}/apk.log") commit_tail=$(tail -n 20 "${TEST_DIR}/commit.log")"
        exit 1
    fi
    podman rm -f "${BUILD_NAME}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1 (md step 1): net1 is created and listed.
    timeout 120 podman network create "${NET1}" >"${TEST_DIR}/net1-create.log" 2>&1
    net1_rc=$?
    podman network ls --format '{{.Name}}' >"${TEST_DIR}/network-ls.log" 2>&1
    test "${net1_rc}" -eq 0 && grep -qx "${NET1}" "${TEST_DIR}/network-ls.log"
    CHECK_RESULT $? 0 0 "创建网络失败：rc=${net1_rc} log=$(cat "${TEST_DIR}/net1-create.log") networks=$(cat "${TEST_DIR}/network-ls.log")"

    # Expected result 2 (md step 2): both net1 containers are running.
    timeout 120 podman run -d --name "${C1}" --network "${NET1}" "${TOOLS_IMAGE}" sleep 300 \
        >"${TEST_DIR}/c1-run.log" 2>&1
    c1_run_rc=$?
    timeout 120 podman run -d --name "${C2}" --network "${NET1}" "${TOOLS_IMAGE}" sleep 300 \
        >"${TEST_DIR}/c2-run.log" 2>&1
    c2_run_rc=$?
    c1_status=$(container_status "${C1}")
    c2_status=$(container_status "${C2}")
    test "${c1_run_rc}" -eq 0 && test "${c2_run_rc}" -eq 0 &&
        test "${c1_status}" = "running" && test "${c2_status}" = "running"
    CHECK_RESULT $? 0 0 "net1 容器未运行：c1=${c1_run_rc}/${c1_status} c2=${c2_run_rc}/${c2_status} log=$(tail -n 5 "${TEST_DIR}/c1-run.log" "${TEST_DIR}/c2-run.log")"

    # Expected result 3 (md step 3): c1 has a private address in the net1 subnet and the route uses its gateway.
    c1_cidr=$(podman inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}/{{.IPPrefixLen}}{{end}}' "${C1}" 2>/dev/null)
    c1_ip=$(container_ip "${C1}")
    net1_subnet=$(podman network inspect "${NET1}" -f '{{range .Subnets}}{{.Subnet}}{{end}}' 2>/dev/null)
    net1_gateway=$(podman network inspect "${NET1}" -f '{{range .Subnets}}{{.Gateway}}{{end}}' 2>/dev/null)
    podman exec "${C1}" ip -br addr >"${TEST_DIR}/c1-addr.log" 2>&1
    addr_rc=$?
    podman exec "${C1}" ip route >"${TEST_DIR}/c1-route.log" 2>&1
    route_rc=$?
    net1_base=${net1_subnet%/*}
    net1_base=${net1_base%.*}
    LOG_INFO "c1_cidr='${c1_cidr}' net1_subnet='${net1_subnet}' net1_base='${net1_base}' net1_gateway='${net1_gateway}' addr=$(cat "${TEST_DIR}/c1-addr.log") route=$(cat "${TEST_DIR}/c1-route.log")"
    test "${addr_rc}" -eq 0 && test "${route_rc}" -eq 0 &&
        test -n "${c1_ip}" && test -n "${net1_gateway}" &&
        test "${c1_cidr##*/}" = "${net1_subnet##*/}" &&
        test "${c1_ip%.*}" = "${net1_base}" &&
        grep -qE "^default via ${net1_gateway//./\\.}" "${TEST_DIR}/c1-route.log" &&
        grep -q "${c1_ip}/" "${TEST_DIR}/c1-addr.log"
    CHECK_RESULT $? 0 0 "地址/路由不符：c1_cidr='${c1_cidr}' subnet='${net1_subnet}' gateway='${net1_gateway}' addr_rc=${addr_rc} route_rc=${route_rc} addr=$(cat "${TEST_DIR}/c1-addr.log") route=$(cat "${TEST_DIR}/c1-route.log")"

    # Expected result 4 (md step 4): c1 reaches c2 by container name and by IP with 0% loss.
    c2_ip=$(container_ip "${C2}")
    ping_case "${C1}" "${C2}"
    by_name_rc=${PING_RC}
    by_name_loss=${PING_LOSS}
    by_name_log=${PING_LOG}
    ping_case "${C1}" "${c2_ip}"
    by_ip_rc=${PING_RC}
    by_ip_loss=${PING_LOSS}
    by_ip_log=${PING_LOG}
    test "${by_name_rc}" -eq 0 && test "${by_name_loss}" = "0%" &&
        test "${by_ip_rc}" -eq 0 && test "${by_ip_loss}" = "0%"
    CHECK_RESULT $? 0 0 "net1 内互通失败：name=${by_name_rc}/${by_name_loss} ip=${by_ip_rc}/${by_ip_loss} name_log=$(tail -n 5 "${by_name_log}") ip_log=$(tail -n 5 "${by_ip_log}")"

    # Expected result 5 (md step 5): a name in net2 does not resolve, its IP is reachable with 0% loss.
    timeout 120 podman network create "${NET2}" >"${TEST_DIR}/net2-create.log" 2>&1
    net2_rc=$?
    timeout 120 podman run -d --name "${C3}" --network "${NET2}" "${TOOLS_IMAGE}" sleep 300 \
        >"${TEST_DIR}/c3-run.log" 2>&1
    c3_run_rc=$?
    c3_status=$(container_status "${C3}")
    c3_ip=$(container_ip "${C3}")
    ping_case "${C1}" "${C3}"
    cross_name_rc=${PING_RC}
    cross_name_log=${PING_LOG}
    ping_case "${C1}" "${c3_ip}"
    cross_ip_rc=${PING_RC}
    cross_ip_loss=${PING_LOSS}
    cross_ip_log=${PING_LOG}
    test "${net2_rc}" -eq 0 && test "${c3_run_rc}" -eq 0 && test "${c3_status}" = "running" &&
        test -n "${c3_ip}"
    CHECK_RESULT $? 0 0 "net2/c3 setup failed, isolation cannot be judged: net2_rc=${net2_rc} c3=${c3_run_rc}/${c3_status} c3_ip='${c3_ip}'"

    # Step 5 (upstream): cross-network name resolution must FAIL, IP must work.
    test "${cross_name_rc}" -ne 0 && grep -qiE 'Name or service not known|could not resolve|Name does not resolve' "${cross_name_log}"
    CHECK_RESULT $? 0 0 "cross-network name resolution unexpectedly succeeded or failed for the wrong reason: rc=${cross_name_rc} $(cat "${cross_name_log}")"

    test "${cross_ip_rc}" -eq 0 && test "${cross_ip_loss}" = "0%"
    CHECK_RESULT $? 0 0 "cross-network ping by IP failed: rc=${cross_ip_rc} loss=${cross_ip_loss} ${cross_ip_log}"

    # Expected result 6 (md step 6): both isolate=true networks block traffic in both directions.
    timeout 120 podman network create --opt isolate=true "${NET4}" >"${TEST_DIR}/net4-create.log" 2>&1
    net4_rc=$?
    timeout 120 podman network create --opt isolate=true "${NET5}" >"${TEST_DIR}/net5-create.log" 2>&1
    net5_rc=$?
    timeout 120 podman run -d --name "${C4}" --network "${NET4}" "${TOOLS_IMAGE}" sleep 300 \
        >"${TEST_DIR}/c4-run.log" 2>&1
    c4_run_rc=$?
    timeout 120 podman run -d --name "${C5}" --network "${NET5}" "${TOOLS_IMAGE}" sleep 300 \
        >"${TEST_DIR}/c5-run.log" 2>&1
    c5_run_rc=$?
    c4_status=$(container_status "${C4}")
    c5_status=$(container_status "${C5}")
    c4_ip=$(container_ip "${C4}")
    c5_ip=$(container_ip "${C5}")
    ping_case "${C4}" "${c5_ip}"
    iso_a_rc=${PING_RC}
    iso_a_loss=${PING_LOSS}
    iso_a_log=${PING_LOG}
    ping_case "${C5}" "${c4_ip}"
    iso_b_rc=${PING_RC}
    iso_b_loss=${PING_LOSS}
    iso_b_log=${PING_LOG}
    test "${net4_rc}" -eq 0 && test "${net5_rc}" -eq 0 &&
        test "${c4_run_rc}" -eq 0 && test "${c5_run_rc}" -eq 0 &&
        test "${c4_status}" = "running" && test "${c5_status}" = "running" &&
        test "${iso_a_rc}" -ne 0 && test "${iso_a_loss}" = "100%" &&
        test "${iso_b_rc}" -ne 0 && test "${iso_b_loss}" = "100%"
    CHECK_RESULT $? 0 0 "隔离网络互通异常：net4=${net4_rc} net5=${net5_rc} c4=${c4_run_rc}/${c4_status} c5=${c5_run_rc}/${c5_status} c4->c5=${iso_a_rc}/${iso_a_loss} c5->c4=${iso_b_rc}/${iso_b_loss} logs=$(tail -n 3 "${iso_a_log}" "${iso_b_log}")"

    # Expected result 7 (md step 7): isolate=true network and a normal network stay reachable both ways.
    c1_ip=$(container_ip "${C1}")
    ping_case "${C4}" "${c1_ip}"
    normal_a_rc=${PING_RC}
    normal_a_loss=${PING_LOSS}
    normal_a_log=${PING_LOG}
    ping_case "${C1}" "${c4_ip}"
    normal_b_rc=${PING_RC}
    normal_b_loss=${PING_LOSS}
    normal_b_log=${PING_LOG}
    test "${normal_a_rc}" -eq 0 && test "${normal_a_loss}" = "0%" &&
        test "${normal_b_rc}" -eq 0 && test "${normal_b_loss}" = "0%"
    CHECK_RESULT $? 0 0 "隔离网络与普通网络互通异常：c4->c1=${normal_a_rc}/${normal_a_loss} c1->c4=${normal_b_rc}/${normal_b_loss} logs=$(tail -n 3 "${normal_a_log}" "${normal_b_log}")"

    # Expected result 8 (md step 8): all containers and custom networks are removed, podman network remains.
    timeout 120 podman rm -f "${C1}" "${C2}" "${C3}" "${C4}" "${C5}" >"${TEST_DIR}/rm.log" 2>&1
    rm_rc=$?
    timeout 120 podman network rm "${NET1}" "${NET2}" "${NET4}" "${NET5}" >"${TEST_DIR}/net-rm.log" 2>&1
    net_rm_rc=$?
    podman ps -a --format '{{.Names}}' >"${TEST_DIR}/ps-after.log" 2>&1
    podman network ls --format '{{.Name}}' >"${TEST_DIR}/net-after.log" 2>&1
    ! grep -qxE "${C1}|${C2}|${C3}|${C4}|${C5}" "${TEST_DIR}/ps-after.log"
    no_containers=$?
    ! grep -qxE "${NET1}|${NET2}|${NET4}|${NET5}" "${TEST_DIR}/net-after.log"
    no_networks=$?
    grep -qx "podman" "${TEST_DIR}/net-after.log"
    builtin_kept=$?
    test "${rm_rc}" -eq 0 && test "${net_rm_rc}" -eq 0 && test "${no_containers}" -eq 0 &&
        test "${no_networks}" -eq 0 && test "${builtin_kept}" -eq 0
    CHECK_RESULT $? 0 0 "清理不彻底：rm_rc=${rm_rc} net_rm_rc=${net_rm_rc} containers=$(cat "${TEST_DIR}/ps-after.log") networks=$(cat "${TEST_DIR}/net-after.log") log=$(cat "${TEST_DIR}/rm.log" "${TEST_DIR}/net-rm.log")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_all
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
