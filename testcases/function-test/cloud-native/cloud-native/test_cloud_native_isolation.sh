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
# @Desc      :   default container isolation versus privileged/host-namespace containers
# @TC        :   TC-TR-0023-05
# @Upstream  :   testcases/functional/cloud-native/TC-TR-0023-05.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_cloud_native_isolation"
# 镜像选型依据：alpine 是 riscv64 可达的最小基础镜像；容器内需要 ip/mount/nc/ls/cat/wc/grep，
# 故 apk add iproute2 iputils netcat-openbsd 后 podman commit 出本用例专用的本地工具镜像。
BASE_IMAGE="docker.io/library/alpine:3.21"
TOOLS_IMAGE="localhost/ruyi-cn05-tools:1"
BUILD_NAME="ruyi-cn05-build"
C1="ruyi-cn05-c1"
C2="ruyi-cn05-c2"
C3="ruyi-cn05-c3"
C4="ruyi-cn05-c4"
HOST_SECRET="/root/ruyi-cn05-host-secret.txt"
CAP_SYS_ADMIN_BIT=2097152

function cleanup_all() {
    if [ -n "${SRV1_PID:-}" ]; then
        kill "${SRV1_PID}" >/dev/null 2>&1
        SRV1_PID=""
    fi
    if [ -n "${SRV2_PID:-}" ]; then
        kill "${SRV2_PID}" >/dev/null 2>&1
        SRV2_PID=""
    fi
    podman rm -f "${C1}" "${C2}" "${C3}" "${C4}" "${BUILD_NAME}" >/dev/null 2>&1
    podman rmi -f "${TOOLS_IMAGE}" >/dev/null 2>&1
    podman rmi -f "${BASE_IMAGE}" >/dev/null 2>&1
    rm -f "${HOST_SECRET}"
    rm -rf "${TEST_DIR}"
}

function container_status() {
    podman inspect -f '{{.State.Status}}' "$1" 2>/dev/null
}

function cap_field() {
    # usage: cap_field <file> <field>; reads "CapEff:" or "Seccomp:" from /proc/self/status output
    awk -v key="$2" '$1 == key ":" {print $2; exit}' "$1"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    DNF_INSTALL "podman python3 iproute2"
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
        LOG_ERROR "构造隔离测试工具镜像失败：apk_rc=${apk_rc} commit_rc=${commit_rc} apk_tail=$(tail -n 20 "${TEST_DIR}/apk.log") commit_tail=$(tail -n 20 "${TEST_DIR}/commit.log")"
        exit 1
    fi
    podman rm -f "${BUILD_NAME}" >/dev/null 2>&1

    echo "ruyi-isolation-secret" >"${HOST_SECRET}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1 (md step 1): default, privileged, host-PID and host-network containers all run.
    timeout 120 podman run -d --name "${C1}" "${TOOLS_IMAGE}" sleep 300 >"${TEST_DIR}/c1.log" 2>&1
    c1_rc=$?
    timeout 120 podman run -d --name "${C2}" --privileged "${TOOLS_IMAGE}" sleep 300 >"${TEST_DIR}/c2.log" 2>&1
    c2_rc=$?
    timeout 120 podman run -d --name "${C3}" --pid=host "${TOOLS_IMAGE}" sleep 300 >"${TEST_DIR}/c3.log" 2>&1
    c3_rc=$?
    timeout 120 podman run -d --name "${C4}" --network=host "${TOOLS_IMAGE}" sleep 300 >"${TEST_DIR}/c4.log" 2>&1
    c4_rc=$?
    c1_status=$(container_status "${C1}")
    c2_status=$(container_status "${C2}")
    c3_status=$(container_status "${C3}")
    c4_status=$(container_status "${C4}")
    test "${c1_rc}" -eq 0 && test "${c2_rc}" -eq 0 && test "${c3_rc}" -eq 0 && test "${c4_rc}" -eq 0 &&
        test "${c1_status}" = "running" && test "${c2_status}" = "running" &&
        test "${c3_status}" = "running" && test "${c4_status}" = "running"
    CHECK_RESULT $? 0 0 "对照容器未全部运行：rc=${c1_rc}/${c2_rc}/${c3_rc}/${c4_rc} status=${c1_status}/${c2_status}/${c3_status}/${c4_status} logs=$(tail -n 3 "${TEST_DIR}/c1.log" "${TEST_DIR}/c2.log" "${TEST_DIR}/c3.log" "${TEST_DIR}/c4.log")"

    # Expected result 2 (md step 2): default container drops CAP_SYS_ADMIN and filters with seccomp;
    # the privileged container has CAP_SYS_ADMIN and seccomp disabled.
    podman exec "${C1}" grep -E 'CapEff|Seccomp' /proc/self/status >"${TEST_DIR}/c1-status.log" 2>&1
    c1_grep_rc=$?
    podman exec "${C2}" grep -E 'CapEff|Seccomp' /proc/self/status >"${TEST_DIR}/c2-status.log" 2>&1
    c2_grep_rc=$?
    c1_cap_hex=$(cap_field "${TEST_DIR}/c1-status.log" "CapEff")
    c1_seccomp=$(cap_field "${TEST_DIR}/c1-status.log" "Seccomp")
    c2_cap_hex=$(cap_field "${TEST_DIR}/c2-status.log" "CapEff")
    c2_seccomp=$(cap_field "${TEST_DIR}/c2-status.log" "Seccomp")
    c1_cap_val=$((16#${c1_cap_hex:-0}))
    c2_cap_val=$((16#${c2_cap_hex:-0}))
    LOG_INFO "c1 CapEff=${c1_cap_hex} Seccomp=${c1_seccomp}; c2 CapEff=${c2_cap_hex} Seccomp=${c2_seccomp}"
    test "${c1_grep_rc}" -eq 0 && test "${c2_grep_rc}" -eq 0 &&
        test $((c1_cap_val & CAP_SYS_ADMIN_BIT)) -eq 0 && test "${c1_seccomp}" = "2" &&
        test $((c2_cap_val & CAP_SYS_ADMIN_BIT)) -ne 0 && test "${c2_seccomp}" = "0"
    CHECK_RESULT $? 0 0 "能力/seccomp 不符：c1_cap=${c1_cap_hex} c1_seccomp=${c1_seccomp} c2_cap=${c2_cap_hex} c2_seccomp=${c2_seccomp} logs=$(cat "${TEST_DIR}/c1-status.log" "${TEST_DIR}/c2-status.log")"

    # Expected result 3 (md step 3): mounting tmpfs is denied in c1 and succeeds in c2.
    podman exec "${C1}" sh -c 'mkdir -p /mnt/x && mount -t tmpfs tmpfs /mnt/x' >"${TEST_DIR}/c1-mount.log" 2>&1
    c1_mount_rc=$?
    podman exec "${C2}" sh -c 'mkdir -p /mnt/x && mount -t tmpfs tmpfs /mnt/x' >"${TEST_DIR}/c2-mount.log" 2>&1
    c2_mount_rc=$?
    test "${c1_mount_rc}" -ne 0 && grep -qi 'permission denied' "${TEST_DIR}/c1-mount.log" &&
        test "${c2_mount_rc}" -eq 0
    CHECK_RESULT $? 0 0 "挂载行为不符：c1_rc=${c1_mount_rc} c2_rc=${c2_mount_rc} c1_log=$(cat "${TEST_DIR}/c1-mount.log") c2_log=$(cat "${TEST_DIR}/c2-mount.log")"

    # Expected result 4 (md step 4): c1 sees no /dev/mem, /dev/kvm or block device; c2 sees them.
    podman exec "${C1}" ls /dev >"${TEST_DIR}/c1-dev.log" 2>&1
    c1_dev_rc=$?
    podman exec "${C2}" ls /dev >"${TEST_DIR}/c2-dev.log" 2>&1
    c2_dev_rc=$?
    c1_dev_count=$(grep -c . "${TEST_DIR}/c1-dev.log")
    c2_dev_count=$(grep -c . "${TEST_DIR}/c2-dev.log")
    ! grep -qxE 'mem|kvm' "${TEST_DIR}/c1-dev.log"
    c1_forbidden_ok=$?
    ! grep -qE '^(sd[a-z]+[0-9]*|vd[a-z]+[0-9]*|nvme[0-9]+n[0-9]+|nvme[0-9]+|mmcblk[0-9]+(p[0-9]+)?)$' "${TEST_DIR}/c1-dev.log"
    c1_no_block=$?
    grep -qx 'mem' "${TEST_DIR}/c2-dev.log"
    c2_mem_ok=$?
    grep -qE '^(sd[a-z]+[0-9]*|vd[a-z]+[0-9]*|nvme[0-9]+n[0-9]+|nvme[0-9]+|mmcblk[0-9]+(p[0-9]+)?)$' "${TEST_DIR}/c2-dev.log"
    c2_block_ok=$?
    LOG_INFO "c1 devices(${c1_dev_count}): $(tr '\n' ' ' <"${TEST_DIR}/c1-dev.log"); c2 devices(${c2_dev_count}): $(tr '\n' ' ' <"${TEST_DIR}/c2-dev.log")"
    test "${c1_dev_rc}" -eq 0 && test "${c2_dev_rc}" -eq 0 &&
        test "${c1_forbidden_ok}" -eq 0 && test "${c1_no_block}" -eq 0 &&
        test "${c2_mem_ok}" -eq 0 && test "${c2_block_ok}" -eq 0 &&
        test "${c2_dev_count}" -gt "${c1_dev_count}"
    CHECK_RESULT $? 0 0 "设备可见范围不符：c1(${c1_dev_count})=$(tr '\n' ' ' <"${TEST_DIR}/c1-dev.log") c2(${c2_dev_count})=$(tr '\n' ' ' <"${TEST_DIR}/c2-dev.log")"

    # Expected result 5 (md step 5): the host file is not visible inside c1.
    test -f "${HOST_SECRET}"
    host_secret_ok=$?
    podman exec "${C1}" cat "${HOST_SECRET}" >"${TEST_DIR}/c1-cat.log" 2>&1
    c1_cat_rc=$?
    test "${host_secret_ok}" -eq 0 && test "${c1_cat_rc}" -ne 0 &&
        grep -qiE 'no such file|not found' "${TEST_DIR}/c1-cat.log"
    CHECK_RESULT $? 0 0 "容器可见宿主文件：host_secret_ok=${host_secret_ok} c1_cat_rc=${c1_cat_rc} log=$(cat "${TEST_DIR}/c1-cat.log")"

    # Expected result 6 (md step 6): the container engine control sockets are invisible in c1 and c2.
    podman exec "${C1}" sh -c 'test ! -e /run/podman && test ! -e /var/run/docker.sock' >"${TEST_DIR}/c1-sock.log" 2>&1
    c1_sock_rc=$?
    podman exec "${C2}" sh -c 'test ! -e /run/podman && test ! -e /var/run/docker.sock' >"${TEST_DIR}/c2-sock.log" 2>&1
    c2_sock_rc=$?
    test "${c1_sock_rc}" -eq 0 && test "${c2_sock_rc}" -eq 0
    CHECK_RESULT $? 0 0 "容器内可见引擎 socket：c1_rc=${c1_sock_rc} c2_rc=${c2_sock_rc}"

    # Expected result 7 (md step 7): c1 is in its own cgroup namespace with a handful of processes,
    # while the host-PID container sees the host process scale.
    podman exec "${C1}" cat /proc/1/cgroup >"${TEST_DIR}/c1-cgroup.log" 2>&1
    cgroup_rc=$?
    c1_procs=$(podman exec "${C1}" sh -c 'ls /proc | grep -c "^[0-9]"' 2>/dev/null)
    c3_procs=$(podman exec "${C3}" sh -c 'ls /proc | grep -c "^[0-9]"' 2>/dev/null)
    host_procs=$(ls /proc | grep -c '^[0-9]')
    LOG_INFO "c1 cgroup=$(tr '\n' ' ' <"${TEST_DIR}/c1-cgroup.log"); c1_procs=${c1_procs} c3_procs=${c3_procs} host_procs=${host_procs}"
    test "${cgroup_rc}" -eq 0 && grep -qx '0::/' "${TEST_DIR}/c1-cgroup.log" &&
        test "${c1_procs}" -lt 10 && test "${c3_procs}" -gt "${c1_procs}" &&
        test "${c3_procs}" -ge "$((host_procs / 2))"
    CHECK_RESULT $? 0 0 "cgroup/进程视图不符：c1_cgroup='$(tr '\n' ' ' <"${TEST_DIR}/c1-cgroup.log")' c1_procs=${c1_procs} c3_procs=${c3_procs} host_procs=${host_procs}"

    # Expected result 8 (md step 8): host ports honour bind address; host-network container sees localhost.
    python3 -m http.server 18080 --bind 0.0.0.0 >"${TEST_DIR}/srv18080.log" 2>&1 &
    SRV1_PID=$!
    python3 -m http.server 18081 --bind 127.0.0.1 >"${TEST_DIR}/srv18081.log" 2>&1 &
    SRV2_PID=$!
    srv_ready=1
    for _ in $(seq 1 20); do
        ss -ltn 2>/dev/null | grep -q ':18080 ' && ss -ltn 2>/dev/null | grep -q ':18081 ' && srv_ready=0 && break
        sleep 1
    done
    gateway=$(podman exec "${C1}" ip route 2>/dev/null | awk '/^default/ {print $3; exit}')
    podman exec "${C1}" nc -z -w 2 "${gateway}" 18080 >"${TEST_DIR}/nc-c1-18080.log" 2>&1
    c1_18080_rc=$?
    podman exec "${C1}" nc -z -w 2 "${gateway}" 18081 >"${TEST_DIR}/nc-c1-18081.log" 2>&1
    c1_18081_rc=$?
    podman exec "${C1}" nc -z -w 2 "${gateway}" 18082 >"${TEST_DIR}/nc-c1-18082.log" 2>&1
    c1_18082_rc=$?
    podman exec "${C4}" nc -z -w 2 127.0.0.1 18081 >"${TEST_DIR}/nc-c4-18081.log" 2>&1
    c4_18081_rc=$?
    podman exec "${C4}" nc -z -w 2 127.0.0.1 18082 >"${TEST_DIR}/nc-c4-18082.log" 2>&1
    c4_18082_rc=$?
    LOG_INFO "gateway='${gateway}' c1 18080=${c1_18080_rc} 18081=${c1_18081_rc} 18082=${c1_18082_rc}; c4 18081=${c4_18081_rc} 18082=${c4_18082_rc}"
    test "${srv_ready}" -eq 0 && test -n "${gateway}" &&
        test "${c1_18080_rc}" -eq 0 && test "${c1_18081_rc}" -ne 0 && test "${c1_18082_rc}" -ne 0 &&
        test "${c4_18081_rc}" -eq 0 && test "${c4_18082_rc}" -ne 0
    CHECK_RESULT $? 0 0 "宿主端口可达性不符：srv_ready=${srv_ready} gateway='${gateway}' c1(18080/18081/18082)=${c1_18080_rc}/${c1_18081_rc}/${c1_18082_rc} c4(18081/18082)=${c4_18081_rc}/${c4_18082_rc}"

    # Expected result 9 (md step 9): containers, host file and temporary services are all cleaned up.
    kill "${SRV1_PID}" "${SRV2_PID}" >/dev/null 2>&1
    SRV1_PID=""
    SRV2_PID=""
    sleep 1
    timeout 120 podman rm -f "${C1}" "${C2}" "${C3}" "${C4}" >"${TEST_DIR}/rm.log" 2>&1
    rm_rc=$?
    rm -f "${HOST_SECRET}"
    podman ps -a --format '{{.Names}}' >"${TEST_DIR}/ps-after.log" 2>&1
    ! grep -qxE "${C1}|${C2}|${C3}|${C4}" "${TEST_DIR}/ps-after.log"
    no_containers=$?
    ss -ltn >"${TEST_DIR}/ss-after.log" 2>&1
    ! grep -qE ':(18080|18081) ' "${TEST_DIR}/ss-after.log"
    no_services=$?
    test "${rm_rc}" -eq 0 && test "${no_containers}" -eq 0 &&
        test "${no_services}" -eq 0 && test ! -e "${HOST_SECRET}"
    CHECK_RESULT $? 0 0 "清理不彻底：rm_rc=${rm_rc} containers=$(cat "${TEST_DIR}/ps-after.log") listeners=$(grep -E ':(18080|18081) ' "${TEST_DIR}/ss-after.log") secret_exists=$(test -e "${HOST_SECRET}" && echo yes || echo no)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_all
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
