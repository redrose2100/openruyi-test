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
# @Desc      :   podman image is available, carries a digest, runs and can be removed
# @TC        :   TC-TR-0023-01
# @Upstream  :   testcases/functional/cloud-native/TC-TR-0023-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/cloud-native/common/cn_fixture.sh"

TEST_DIR="/tmp/oe_test_cloud_native_image"
# 基础镜像由环境预置（不再依赖 docker.io / registry.redhat.io 等外站）。镜像从
# CN_BASE_IMAGE 派生出本用例专用 tag，所有断言都基于这个本地 tag。
CN_BASE_IMAGE="${CN_BASE_IMAGE:-localhost/openruyi-ci/base:latest}"
CASE_IMAGE="localhost/ruyi-cn01-image:1"
CONTAINER_NAME="ruyi-cn-verify"

function cleanup_containers() {
    podman rm -f "${CONTAINER_NAME}-digest" >/dev/null 2>&1
    podman rm -f "${CONTAINER_NAME}" >/dev/null 2>&1
    podman rmi -f "${CASE_IMAGE}" >/dev/null 2>&1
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
    cn_ensure_base_image "${TEST_DIR}" "sh uname cat grep ls"
    if [ $? -ne 0 ]; then
        LOG_ERROR "fixture: 无法构建本地基础镜像 ${CN_BASE_IMAGE}"
        exit 1
    fi
    podman rmi -f "${CASE_IMAGE}" >/dev/null 2>&1
    podman tag "${CN_BASE_IMAGE}" "${CASE_IMAGE}"
    tag_rc=$?
    test "${tag_rc}" -eq 0 && podman image exists "${CASE_IMAGE}"
    CHECK_RESULT $? 0 0 "cannot derive ${CASE_IMAGE} from ${CN_BASE_IMAGE}: rc=${tag_rc}"
    # /bin/sh 与 uname 是后面 run 断言的前提：镜像不自带就是夹具缺口。
    probe_out=$(podman run --rm "${CASE_IMAGE}" /bin/sh -c 'for t in sh uname cat grep ls; do command -v "$t" >/dev/null 2>&1 || printf "%s " "$t"; done' 2>"${TEST_DIR}/probe.log")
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
    LOG_INFO "oci_runtime='${oci_runtime}' rc=${runtime_rc}"
    test "${runtime_rc}" -eq 0 && printf '%s\n' "${oci_runtime}" | grep -qE '^(crun|runc|youki|kata-runtime)$'
    CHECK_RESULT $? 0 0 "默认 OCI 运行时异常：rc=${runtime_rc} runtime='${oci_runtime}' log=$(cat "${TEST_DIR}/runtime.log")"

    # Expected result 2 (md step 2): the image is usable, i.e. it runs and prints its own output.
    # （原来断言"从 registry 拉取成功"：离线环境里拉不动就红，而且本地已有同 tag 时
    #  pull 直接 return 0，"拉取"从未发生也算过。改为判镜像真的能跑。）
    podman run --rm --name "${CONTAINER_NAME}-digest" "${CASE_IMAGE}" /bin/sh -c 'echo ok' >"${TEST_DIR}/run-smoke.log" 2>&1
    smoke_rc=$?
    grep -qx 'ok' "${TEST_DIR}/run-smoke.log"
    CHECK_RESULT $? 0 0 "image ${CASE_IMAGE} does not run, rc=${smoke_rc}: $(tail -n 10 "${TEST_DIR}/run-smoke.log")"

    # Expected result 3 (md step 3): the image carries a well-formed local digest.
    # 拉取转录里的 `Digest:` 行不再当判据（podman 非 TTY 时不打印，且那是 registry 口径）；
    # 这里判 podman 实际存下来的 digest，证据是可运行的镜像本体。
    local_digest=$(podman image inspect --format '{{.Digest}}' "${CASE_IMAGE}" 2>"${TEST_DIR}/inspect.log")
    inspect_rc=$?
    repo_digest=$(podman image inspect --format '{{index .RepoDigests 0}}' "${CASE_IMAGE}" 2>>"${TEST_DIR}/inspect.log")
    LOG_INFO "digests: local='${local_digest}' repo='${repo_digest}' inspect_rc=${inspect_rc}"
    test "${inspect_rc}" -eq 0 && printf '%s\n' "${local_digest}" | grep -qE '^sha256:[0-9a-f]{64}$'
    CHECK_RESULT $? 0 0 "local image digest is missing or malformed: rc=${inspect_rc} local_digest='${local_digest}' repo_digest='${repo_digest}': $(tail -n 10 "${TEST_DIR}/inspect.log")"

    # Expected result 4 (md step 4): the image architecture matches the host, and it runs natively.
    arch_now=$(podman image inspect --format '{{.Architecture}}' "${CASE_IMAGE}" 2>/dev/null)
    test -n "${arch_now}" && test "${arch_now}" = "${host_arch}"
    CHECK_RESULT $? 0 0 "image architecture '${arch_now}' does not match host '${host_arch}'"
    timeout 120 podman run --rm --name "${CONTAINER_NAME}" "${CASE_IMAGE}" uname -m \
        >"${TEST_DIR}/run.log" 2>&1
    run_rc=$?
    container_arch=$(tr -d '\r' <"${TEST_DIR}/run.log" | tail -n 1)
    LOG_INFO "container_arch=${container_arch} host_arch=${host_arch}"
    test "${run_rc}" -eq 0 && test "${container_arch}" = "${host_arch}"
    CHECK_RESULT $? 0 0 "容器架构与宿主不一致：rc=${run_rc} container_arch='${container_arch}' host_arch='${host_arch}' tail=$(tail -n 10 "${TEST_DIR}/run.log")"

    # Expected result 5 (md step 5): rmi succeeds and the image is no longer listed.
    # 正对照：rmi 前清单里必须看到本用例镜像；rmi 后清单里必须还看到基础镜像，
    # 否则"清单里没有 alpine"在 podman images 整体失效时也会成立。
    podman images --format '{{.Repository}}:{{.Tag}}' >"${TEST_DIR}/images-before-rmi.log" 2>&1
    before_rc=$?
    grep -qx "${CASE_IMAGE}" "${TEST_DIR}/images-before-rmi.log"
    CHECK_RESULT $? 0 0 "${CASE_IMAGE} is not listed before rmi (rc=${before_rc}): $(cat "${TEST_DIR}/images-before-rmi.log")"
    timeout 120 podman rmi "${CASE_IMAGE}" >"${TEST_DIR}/rmi.log" 2>&1
    rmi_rc=$?
    podman image exists "${CASE_IMAGE}"
    exists_after_rc=$?
    podman images --format '{{.Repository}}:{{.Tag}}' >"${TEST_DIR}/images-after-rmi.log" 2>&1
    after_rc=$?
    test "${rmi_rc}" -eq 0 && test "${after_rc}" -eq 0 && test "${exists_after_rc}" -ne 0 &&
        grep -qx "${CN_BASE_IMAGE}" "${TEST_DIR}/images-after-rmi.log" &&
        ! grep -qx "${CASE_IMAGE}" "${TEST_DIR}/images-after-rmi.log"
    CHECK_RESULT $? 0 0 "镜像删除失败：rmi_rc=${rmi_rc} exists_rc=${exists_after_rc} images_rc=${after_rc} rmi_log=$(tail -n 10 "${TEST_DIR}/rmi.log") images=$(cat "${TEST_DIR}/images-after-rmi.log")"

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
