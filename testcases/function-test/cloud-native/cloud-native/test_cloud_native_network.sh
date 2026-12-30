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
# @Desc      :   podman container network address, routing, DNS, connectivity and isolation
# @TC        :   TC-TR-0023-03
# @Upstream  :   testcases/functional/cloud-native/TC-TR-0023-03.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/cloud-native/common/cn_fixture.sh"

TEST_DIR="/tmp/oe_test_cloud_native_network"
# 基础镜像由环境预置（不再依赖 docker.io，也不再在容器里 apk add 外站包）。镜像必须
# 自带 ip/ping/nc 等工具，缺了按夹具缺口 skip。
CN_BASE_IMAGE="${CN_BASE_IMAGE:-localhost/openruyi-ci/base:latest}"
CASE_IMAGE="localhost/ruyi-cn03-image:1"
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
    podman rm -f "${C1}" "${C2}" "${C3}" "${C4}" "${C5}" >/dev/null 2>&1
    podman network rm -f "${NET1}" "${NET2}" "${NET4}" "${NET5}" >/dev/null 2>&1
    podman rmi -f "${CASE_IMAGE}" >/dev/null 2>&1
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
    # 基础镜像由本用例从发行版自带 busybox 现场构建（不依赖任何外部 registry）；
    # 环境已预置时直接复用。构建失败是夹具问题，判红并给出原因，不许 skip。
    cn_ensure_base_image "${TEST_DIR}" "sh sleep ip ping nc"
    if [ $? -ne 0 ]; then
        LOG_ERROR "fixture: 无法构建本地基础镜像 ${CN_BASE_IMAGE}"
        exit 1
    fi
    podman rmi -f "${CASE_IMAGE}" >/dev/null 2>&1
    podman tag "${CN_BASE_IMAGE}" "${CASE_IMAGE}"
    tag_rc=$?
    test "${tag_rc}" -eq 0 && podman image exists "${CASE_IMAGE}"
    CHECK_RESULT $? 0 0 "cannot derive ${CASE_IMAGE} from ${CN_BASE_IMAGE}: rc=${tag_rc}"
    # 镜像必须自带 ip/ping/nc：缺哪个报哪个，不联网补装。
    probe_out=$(podman run --rm "${CASE_IMAGE}" /bin/sh -c \
        'for t in sh sleep ip ping nc; do command -v "$t" >/dev/null 2>&1 || printf "%s " "$t"; done' \
        2>"${TEST_DIR}/probe.log")
    probe_rc=$?
    if [ "${probe_rc}" -ne 0 ]; then
        LOG_ERROR "fixture: 镜像内 /bin/sh 无法执行（rc=${probe_rc}）：$(tail -n 3 "${TEST_DIR}/probe.log" | tr '\n' '|')"
        exit 1
    fi
    if [ -n "${probe_out}" ]; then
        LOG_ERROR "fixture: 镜像内缺少命令:${probe_out}"
        exit 1
    fi
    LOG_INFO "case image ${CASE_IMAGE} derived from ${CN_BASE_IMAGE}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1 (md step 1): net1 is created and listed.
    timeout 120 podman network create "${NET1}" >"${TEST_DIR}/net1-create.log" 2>&1
    net1_rc=$?
    podman network ls --format '{{.Name}}' >"${TEST_DIR}/network-ls.log" 2>&1
    ls_rc=$?
    test "${net1_rc}" -eq 0 && test "${ls_rc}" -eq 0 && grep -qx "${NET1}" "${TEST_DIR}/network-ls.log"
    CHECK_RESULT $? 0 0 "创建网络失败：rc=${net1_rc} ls_rc=${ls_rc} log=$(cat "${TEST_DIR}/net1-create.log") networks=$(cat "${TEST_DIR}/network-ls.log")"

    # Expected result 2 (md step 2): both net1 containers are running.
    timeout 120 podman run -d --name "${C1}" --network "${NET1}" "${CASE_IMAGE}" sleep 300 \
        >"${TEST_DIR}/c1-run.log" 2>&1
    c1_run_rc=$?
    timeout 120 podman run -d --name "${C2}" --network "${NET1}" "${CASE_IMAGE}" sleep 300 \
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
        test -n "${c1_cidr}" && test -n "${c1_ip}" && test -n "${net1_subnet}" && test -n "${net1_gateway}" &&
        test "${c1_cidr##*/}" = "${net1_subnet##*/}" &&
        test "${c1_ip%.*}" = "${net1_base}" &&
        grep -qE "^default via ${net1_gateway//./\\.}" "${TEST_DIR}/c1-route.log" &&
        grep -q "${c1_ip}/" "${TEST_DIR}/c1-addr.log"
    CHECK_RESULT $? 0 0 "地址/路由不符：c1_cidr='${c1_cidr}' subnet='${net1_subnet}' gateway='${net1_gateway}' addr_rc=${addr_rc} route_rc=${route_rc} addr=$(cat "${TEST_DIR}/c1-addr.log") route=$(cat "${TEST_DIR}/c1-route.log")"

    # Expected result 4 (md step 4): c1 reaches c2 by container name and by IP with 0% loss.
    c2_ip=$(container_ip "${C2}")
    test -n "${c2_ip}"
    CHECK_RESULT $? 0 0 "cannot read c2's address: '${c2_ip}'"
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
    timeout 120 podman run -d --name "${C3}" --network "${NET2}" "${CASE_IMAGE}" sleep 300 \
        >"${TEST_DIR}/c3-run.log" 2>&1
    c3_run_rc=$?
    c3_status=$(container_status "${C3}")
    c3_ip=$(container_ip "${C3}")
    test "${net2_rc}" -eq 0 && test "${c3_run_rc}" -eq 0 && test "${c3_status}" = "running" &&
        test -n "${c3_ip}"
    CHECK_RESULT $? 0 0 "net2/c3 setup failed, isolation cannot be judged: net2_rc=${net2_rc} c3=${c3_run_rc}/${c3_status} c3_ip='${c3_ip}'"
    ping_case "${C1}" "${C3}"
    cross_name_rc=${PING_RC}
    cross_name_loss=${PING_LOSS}
    cross_name_log=${PING_LOG}
    ping_case "${C1}" "${c3_ip}"
    cross_ip_rc=${PING_RC}
    cross_ip_loss=${PING_LOSS}
    cross_ip_log=${PING_LOG}

    # Step 5 (upstream): cross-network name resolution must FAIL while the IP works.
    # 判据用 rc：同一条通路按 IP 必须通（正对照），所以按名字失败只能是解析问题；
    # ping 的报错文案（glibc/musl 不同）只进日志。
    # 结构性判据：按名字没解析出来时 ping 根本没发包（没有 "N% packet loss" 统计行）；
    # 若名字解析成功但地址不可达，会打出 100% loss —— 那是"能解析但不通"，本用例要的是
    # "解析不到"，所以 loss 字段必须为空。
    LOG_INFO "cross-name rc=${cross_name_rc} loss='${cross_name_loss}': $(tail -n 2 "${cross_name_log}" | tr '\n' '|')"
    test "${cross_ip_rc}" -eq 0 && test "${cross_ip_loss}" = "0%" &&
        test "${cross_name_rc}" -ne 0 && test -z "${cross_name_loss}"
    CHECK_RESULT $? 0 0 "cross-network name isolation failed: name_rc=${cross_name_rc} ip_rc=${cross_ip_rc}/${cross_ip_loss}: $(cat "${cross_name_log}" "${cross_ip_log}")"

    test "${cross_ip_rc}" -eq 0 && test "${cross_ip_loss}" = "0%"
    CHECK_RESULT $? 0 0 "cross-network ping by IP failed: rc=${cross_ip_rc} loss=${cross_ip_loss} $(cat "${cross_ip_log}")"

    # Expected result 6 (md step 6): both isolate=true networks block traffic in both directions.
    timeout 120 podman network create --opt isolate=true "${NET4}" >"${TEST_DIR}/net4-create.log" 2>&1
    net4_rc=$?
    timeout 120 podman network create --opt isolate=true "${NET5}" >"${TEST_DIR}/net5-create.log" 2>&1
    net5_rc=$?
    timeout 120 podman run -d --name "${C4}" --network "${NET4}" "${CASE_IMAGE}" sleep 300 \
        >"${TEST_DIR}/c4-run.log" 2>&1
    c4_run_rc=$?
    timeout 120 podman run -d --name "${C5}" --network "${NET5}" "${CASE_IMAGE}" sleep 300 \
        >"${TEST_DIR}/c5-run.log" 2>&1
    c5_run_rc=$?
    c4_status=$(container_status "${C4}")
    c5_status=$(container_status "${C5}")
    c4_ip=$(container_ip "${C4}")
    c5_ip=$(container_ip "${C5}")
    test "${net4_rc}" -eq 0 && test "${net5_rc}" -eq 0 &&
        test "${c4_run_rc}" -eq 0 && test "${c5_run_rc}" -eq 0 &&
        test "${c4_status}" = "running" && test "${c5_status}" = "running" &&
        test -n "${c4_ip}" && test -n "${c5_ip}"
    CHECK_RESULT $? 0 0 "隔离网络/容器未建好，隔离无法判定：net4=${net4_rc} net5=${net5_rc} c4=${c4_run_rc}/${c4_status} c5=${c5_run_rc}/${c5_status} ips=${c4_ip}/${c5_ip}"
    ping_case "${C4}" "${c5_ip}"
    iso_a_rc=${PING_RC}
    iso_a_loss=${PING_LOSS}
    iso_a_log=${PING_LOG}
    ping_case "${C5}" "${c4_ip}"
    iso_b_rc=${PING_RC}
    iso_b_loss=${PING_LOSS}
    iso_b_log=${PING_LOG}
    test "${iso_a_rc}" -ne 0 && test "${iso_a_loss}" = "100%" &&
        test "${iso_b_rc}" -ne 0 && test "${iso_b_loss}" = "100%"
    CHECK_RESULT $? 0 0 "隔离网络互通异常：c4->c5=${iso_a_rc}/${iso_a_loss} c5->c4=${iso_b_rc}/${iso_b_loss} logs=$(tail -n 3 "${iso_a_log}" "${iso_b_log}")"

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

    # Expected result 8 (md step 8): all containers and custom networks are removed, the engine's
    # default network remains. 正对照：删除前清单里必须看到 C1..C5 与 NET*，删除后的网络清单
    # 必须非空（默认网络还在）——否则"清单里没有它们"在 podman 整体失效时也成立。
    podman ps -a --format '{{.Names}}' >"${TEST_DIR}/ps-before.log" 2>&1
    ps_before_rc=$?
    podman network ls --format '{{.Name}}' >"${TEST_DIR}/net-before.log" 2>&1
    net_before_rc=$?
    timeout 120 podman rm -f "${C1}" "${C2}" "${C3}" "${C4}" "${C5}" >"${TEST_DIR}/rm.log" 2>&1
    rm_rc=$?
    timeout 120 podman network rm "${NET1}" "${NET2}" "${NET4}" "${NET5}" >"${TEST_DIR}/net-rm.log" 2>&1
    net_rm_rc=$?
    podman ps -a --format '{{.Names}}' >"${TEST_DIR}/ps-after.log" 2>&1
    ps_after_rc=$?
    podman network ls --format '{{.Name}}' >"${TEST_DIR}/net-after.log" 2>&1
    net_after_rc=$?
    net_left=$(awk 'NF' "${TEST_DIR}/net-after.log" | wc -l)
    test "${rm_rc}" -eq 0 && test "${net_rm_rc}" -eq 0 &&
        test "${ps_before_rc}" -eq 0 && test "${net_before_rc}" -eq 0 &&
        test "${ps_after_rc}" -eq 0 && test "${net_after_rc}" -eq 0 &&
        grep -qx "${C1}" "${TEST_DIR}/ps-before.log" && grep -qx "${C5}" "${TEST_DIR}/ps-before.log" &&
        grep -qx "${NET1}" "${TEST_DIR}/net-before.log" && grep -qx "${NET4}" "${TEST_DIR}/net-before.log" &&
        ! grep -qxE "${C1}|${C2}|${C3}|${C4}|${C5}" "${TEST_DIR}/ps-after.log" &&
        ! grep -qxE "${NET1}|${NET2}|${NET4}|${NET5}" "${TEST_DIR}/net-after.log" &&
        test "${net_left}" -ge 1
    CHECK_RESULT $? 0 0 "清理不彻底：rm_rc=${rm_rc} net_rm_rc=${net_rm_rc} containers=$(cat "${TEST_DIR}/ps-after.log") networks_left=${net_left}=$(cat "${TEST_DIR}/net-after.log") log=$(cat "${TEST_DIR}/rm.log" "${TEST_DIR}/net-rm.log")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_all
    cn_release_base_image
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
