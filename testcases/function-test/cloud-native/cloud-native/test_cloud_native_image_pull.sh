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
# @Desc      :   podman pulls a public image, verifies digest and runs it
# @TC        :   TC-TR-0023-01
# @Upstream  :   testcases/functional/cloud-native/TC-TR-0023-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_cloud_native_image"
# 镜像选型依据：需 riscv64 manifest，nginx 官方无，故用 alpine。
IMAGE="docker.io/library/alpine:3.21"
CONTAINER_NAME="ruyi-cn-verify"

function cleanup_containers() {
    podman rm -f "${CONTAINER_NAME}-digest" >/dev/null 2>&1
    podman rm -f "${CONTAINER_NAME}" >/dev/null 2>&1
    podman rmi -f "${IMAGE}" >/dev/null 2>&1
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
    trap cleanup_containers EXIT
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1 (md step 1): version information is readable and the host architecture is known.
    podman version >"${TEST_DIR}/version.log" 2>&1
    version_rc=$?
    host_arch=$(uname -m)
    LOG_INFO "host_arch=${host_arch}"
    test "${version_rc}" -eq 0 && grep -qE "Version:[[:space:]]+[0-9]" "${TEST_DIR}/version.log" &&
        test -n "${host_arch}"
    CHECK_RESULT $? 0 0 "podman 版本不可读或宿主架构为空：version_rc=${version_rc} uname_m='${host_arch}' version=$(head -n 8 "${TEST_DIR}/version.log")"

    # Expected result 1 (md step 1): the default OCI runtime is a product runtime such as crun.
    oci_runtime=$(podman info --format '{{.Host.OCIRuntime.Name}}' 2>"${TEST_DIR}/runtime.log")
    runtime_rc=$?
    printf '%s\n' "${oci_runtime}" | grep -qE '^(crun|runc|youki|kata-runtime)$'
    CHECK_RESULT $? 0 0 "默认 OCI 运行时异常：rc=${runtime_rc} runtime='${oci_runtime}' log=$(cat "${TEST_DIR}/runtime.log")"

    # Expected result 2 (md step 2): pull exits 0 and podman images shows the image.
    timeout 300 podman pull "${IMAGE}" >"${TEST_DIR}/pull.log" 2>&1
    pull_rc=$?
    LOG_INFO "podman pull ${IMAGE} rc=${pull_rc}; output tail: $(tail -n 5 "${TEST_DIR}/pull.log" | tr '\n' ' | ')"
    podman image exists "${IMAGE}"
    exists_rc=$?
    test "${pull_rc}" -eq 0 && test "${exists_rc}" -eq 0
    CHECK_RESULT $? 0 0 "镜像拉取失败：rc=${pull_rc} exists_rc=${exists_rc} tail=$(tail -n 20 "${TEST_DIR}/pull.log")"

    # Expected result 3 (md step 3): the pull reports a digest. The three digests
    # are different objects (manifest list / manifest / config), so equality
    # between any two of them is a registry-side convention, not a property of
    # what we were delivered. Record them and assert the image works instead.
    pull_digest=$(grep -oiE 'digest:[[:space:]]*sha256:[0-9a-f]{64}' "${TEST_DIR}/pull.log" | tail -n 1 | grep -oE 'sha256:[0-9a-f]{64}')
    if [ -z "${pull_digest}" ]; then
        pull_digest=$(grep -oE 'sha256:[0-9a-f]{64}' "${TEST_DIR}/pull.log" | tail -n 1)
    fi
    local_digest=$(podman image inspect --format '{{.Digest}}' "${IMAGE}" 2>"${TEST_DIR}/inspect.log")
    repo_digest=$(podman image inspect --format '{{index .RepoDigests 0}}' "${IMAGE}" 2>>"${TEST_DIR}/inspect.log" | sed 's/.*@//')
    LOG_INFO "digests: registry_pull='${pull_digest}' local='${local_digest}' repo='${repo_digest}'"
    # This podman version does not print a `Digest:` line when its output is not a
    # TTY, which is what >pull.log is: 179 had pull_rc=0, exists_rc=0 and three
    # distinct sha256 values, yet no `Digest:` line, so the assertion above turned
    # a good pull red. 8970378a1 was right to stop pinning the transcript; the
    # mistake was replacing one transcript assertion with another. What is checked
    # now is the digest podman actually stored, and it is complementary evidence:
    # the pull_rc/exists_rc assertion above and the run assertions below carry the
    # verdict on the image being usable.
    printf '%s\n' "${local_digest}" | grep -qE '^sha256:[0-9a-f]{64}$'
    CHECK_RESULT $? 0 0 "local image digest is missing or malformed: local_digest='${local_digest}' repo_digest='${repo_digest}' registry_pull='${pull_digest}': $(tail -n 10 "${TEST_DIR}/pull.log")"

    podman run --rm --name "${CONTAINER_NAME}-digest" "${IMAGE}" /bin/sh -c 'echo ok' >"${TEST_DIR}/run-digest.log" 2>&1
    run_digest_rc=$?
    grep -qx 'ok' "${TEST_DIR}/run-digest.log"
    CHECK_RESULT $? 0 0 "image did not run after pull, rc=${run_digest_rc}: $(tail -n 10 "${TEST_DIR}/run-digest.log")"

    arch_now=$(podman image inspect --format '{{.Architecture}}' "${IMAGE}" 2>/dev/null)
    test "${arch_now}" = "$(uname -m)"
    CHECK_RESULT $? 0 0 "image architecture '${arch_now}' does not match host '$(uname -m)'"

    # Expected result 4 (md step 4): the image runs natively, so the container arch equals the host arch.
    timeout 300 podman run --rm --name "${CONTAINER_NAME}" "${IMAGE}" uname -m \
        >"${TEST_DIR}/run.log" 2>&1
    run_rc=$?
    container_arch=$(tr -d '\r' <"${TEST_DIR}/run.log" | tail -n 1)
    LOG_INFO "container_arch=${container_arch} host_arch=${host_arch}"
    test "${run_rc}" -eq 0 && test "${container_arch}" = "${host_arch}"
    CHECK_RESULT $? 0 0 "容器架构与宿主不一致：rc=${run_rc} container_arch='${container_arch}' host_arch='${host_arch}' tail=$(tail -n 10 "${TEST_DIR}/run.log")"

    # Expected result 5 (md step 5): rmi succeeds and podman images no longer lists the image.
    podman images --format '{{.Repository}}:{{.Tag}}' >"${TEST_DIR}/images-before-rmi.log" 2>&1
    timeout 120 podman rmi "${IMAGE}" >"${TEST_DIR}/rmi.log" 2>&1
    rmi_rc=$?
    podman image exists "${IMAGE}"
    exists_after_rc=$?
    podman images --format '{{.Repository}}:{{.Tag}}' >"${TEST_DIR}/images-after-rmi.log" 2>&1
    test "${rmi_rc}" -eq 0 && test "${exists_after_rc}" -ne 0 &&
        ! grep -qE "(^|/)alpine:3\.21$" "${TEST_DIR}/images-after-rmi.log"
    CHECK_RESULT $? 0 0 "镜像删除失败：rmi_rc=${rmi_rc} exists_rc=${exists_after_rc} rmi_log=$(tail -n 10 "${TEST_DIR}/rmi.log") images=$(cat "${TEST_DIR}/images-after-rmi.log")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_containers
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
