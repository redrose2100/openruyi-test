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
# @Desc      :   podman container lifecycle, exit code passthrough and removal
# @TC        :   TC-TR-0023-02
# @Upstream  :   testcases/functional/cloud-native/TC-TR-0023-02.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/cloud-native/common/cn_fixture.sh"

TEST_DIR="/tmp/oe_test_cloud_native_lifecycle"
# 基础镜像由环境预置（不再依赖 docker.io）；用例自身从它派生本用例专用 tag。
CN_BASE_IMAGE="${CN_BASE_IMAGE:-localhost/openruyi-ci/base:latest}"
CASE_IMAGE="localhost/ruyi-cn02-image:1"
C1="ruyi-cn02-c1"
C2="ruyi-cn02-c2"

function cleanup_containers() {
    podman rm -f "${C1}" "${C2}" "${C1}-rc" >/dev/null 2>&1
    podman rmi -f "${CASE_IMAGE}" >/dev/null 2>&1
}

function container_status() {
    podman inspect -f '{{.State.Status}}' "$1" 2>/dev/null
}

function wait_container_status() {
    local name=$1
    local want=$2
    local end
    local cur=""

    end=$(($(date +%s) + 30))
    while [ "$(date +%s)" -lt "${end}" ]; do
        cur=$(container_status "${name}")
        [ "${cur}" = "${want}" ] && return 0
        sleep 1
    done
    return 1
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
    cn_ensure_base_image "${TEST_DIR}" "sh sleep"
    if [ $? -ne 0 ]; then
        LOG_ERROR "fixture: 无法构建本地基础镜像 ${CN_BASE_IMAGE}"
        exit 1
    fi
    podman rmi -f "${CASE_IMAGE}" >/dev/null 2>&1
    podman tag "${CN_BASE_IMAGE}" "${CASE_IMAGE}"
    tag_rc=$?
    test "${tag_rc}" -eq 0 && podman image exists "${CASE_IMAGE}"
    CHECK_RESULT $? 0 0 "cannot derive ${CASE_IMAGE} from ${CN_BASE_IMAGE}: rc=${tag_rc}"
    # 本用例在容器里跑 /bin/sh、sleep：缺命令说明夹具构造有问题，判红。
    probe_out=$(podman run --rm "${CASE_IMAGE}" /bin/sh -c 'for t in sh sleep; do command -v "$t" >/dev/null 2>&1 || printf "%s " "$t"; done' 2>"${TEST_DIR}/probe.log")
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

    # Expected result 1 (md step 1): create succeeds and the container is visible as created.
    timeout 120 podman create --name "${C1}" "${CASE_IMAGE}" /bin/sh -c 'echo hello' >"${TEST_DIR}/create.log" 2>&1
    create_rc=$?
    podman ps -a --format '{{.Names}}' >"${TEST_DIR}/ps-a.log" 2>&1
    ps_a_rc=$?
    created_status=$(container_status "${C1}")
    test "${create_rc}" -eq 0 && test "${ps_a_rc}" -eq 0 && grep -qx "${C1}" "${TEST_DIR}/ps-a.log" &&
        test "${created_status}" = "created"
    CHECK_RESULT $? 0 0 "创建容器失败：rc=${create_rc} ps_rc=${ps_a_rc} status='${created_status}' ps=$(cat "${TEST_DIR}/ps-a.log") log=$(cat "${TEST_DIR}/create.log")"

    # Expected result 2 (md step 2): start succeeds and the short program leaves the container exited.
    timeout 120 podman start "${C1}" >"${TEST_DIR}/start.log" 2>&1
    start_rc=$?
    wait_container_status "${C1}" "exited"
    exited_ok=$?
    exited_status=$(container_status "${C1}")
    test "${start_rc}" -eq 0 && test "${exited_ok}" -eq 0 && test "${exited_status}" = "exited"
    CHECK_RESULT $? 0 0 "启动后状态不是 exited：start_rc=${start_rc} status='${exited_status}' log=$(cat "${TEST_DIR}/start.log")"

    # Expected result 3 (md step 3): logs show hello and the program exit code is 0.
    timeout 60 podman logs "${C1}" >"${TEST_DIR}/logs.log" 2>&1
    logs_rc=$?
    stdout=$(tr -d '\r' <"${TEST_DIR}/logs.log" | grep -v '^$' | tail -n 1)
    exit_code=$(podman inspect -f '{{.State.ExitCode}}' "${C1}" 2>"${TEST_DIR}/inspect.log")
    test "${logs_rc}" -eq 0 && test "${stdout}" = "hello" && test "${exit_code}" = "0"
    CHECK_RESULT $? 0 0 "容器输出/退出码不符：logs_rc=${logs_rc} stdout='${stdout}' exit_code='${exit_code}' log=$(cat "${TEST_DIR}/inspect.log")"

    # Expected result 4 (md step 4): the exit code 42 is passed through to the host.
    timeout 120 podman run --rm --name "${C1}-rc" "${CASE_IMAGE}" /bin/sh -c 'exit 42' >"${TEST_DIR}/run42.log" 2>&1
    run42_rc=$?
    test "${run42_rc}" -eq 42
    CHECK_RESULT $? 0 0 "退出码未透传：host_rc=${run42_rc} expected=42 log=$(cat "${TEST_DIR}/run42.log")"

    # Expected result 5 (md step 5): the long-running container is stopped and exits 137.
    timeout 120 podman run -d --name "${C2}" "${CASE_IMAGE}" sleep 300 >"${TEST_DIR}/run-c2.log" 2>&1
    run_c2_rc=$?
    wait_container_status "${C2}" "running"
    running_ok=$?
    timeout 120 podman stop "${C2}" >"${TEST_DIR}/stop.log" 2>&1
    stop_rc=$?
    wait_container_status "${C2}" "exited"
    stopped_ok=$?
    c2_status=$(container_status "${C2}")
    c2_exit=$(podman inspect -f '{{.State.ExitCode}}' "${C2}" 2>/dev/null)
    test "${run_c2_rc}" -eq 0 && test "${running_ok}" -eq 0 && test "${stop_rc}" -eq 0 &&
        test "${stopped_ok}" -eq 0 && test "${c2_status}" = "exited" && test "${c2_exit}" = "137"
    CHECK_RESULT $? 0 0 "长驻容器停止不符：run_rc=${run_c2_rc} running_ok=${running_ok} stop_rc=${stop_rc} status='${c2_status}' exit_code='${c2_exit}' log=$(cat "${TEST_DIR}/stop.log")"

    # Expected result 6 (md step 6): both containers are removed and no longer listed.
    # 正对照：删除前的清单里必须看到 C1/C2，否则"删除后清单里没有它们"在 podman 整体
    # 失效（清单为空/只有报错）时也会成立；rm 的 rc 也必须进判定。
    timeout 120 podman rm "${C1}" "${C2}" >"${TEST_DIR}/rm.log" 2>&1
    rm_rc=$?
    podman ps -a --format '{{.Names}}' >"${TEST_DIR}/ps-a-after.log" 2>&1
    ps_after_rc=$?
    test "${rm_rc}" -eq 0 && test "${ps_after_rc}" -eq 0 &&
        grep -qx "${C1}" "${TEST_DIR}/ps-a.log" && grep -qx "${C2}" "${TEST_DIR}/ps-a.log" &&
        ! grep -qxE "${C1}|${C2}" "${TEST_DIR}/ps-a-after.log"
    CHECK_RESULT $? 0 0 "删除容器失败：rm_rc=${rm_rc} ps_rc=${ps_after_rc} before=$(cat "${TEST_DIR}/ps-a.log") remaining=$(cat "${TEST_DIR}/ps-a-after.log") log=$(cat "${TEST_DIR}/rm.log")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_containers
    cn_release_base_image
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
