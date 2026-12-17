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
# @Desc      :   podman invalid credentials, bad tag, no-space import and cleanup
# @TC        :   TC-TR-0023-04
# @Upstream  :   testcases/functional/cloud-native/TC-TR-0023-04.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_cloud_native_errors"
# 镜像选型依据：需 riscv64 manifest，nginx 官方无，故用 alpine。
IMAGE="docker.io/library/alpine:3.21"
PRIVATE_IMAGE="registry.redhat.io/ubi9/ubi:latest"
MISSING_TAG="docker.io/library/alpine:ruyi-no-such-tag-0000"
BAD_USER="ruyi-no-such-user"
BAD_PASS="RuyiBadPass0000"
HUGE_TAR="${TEST_DIR}/huge-image.tar"
TINY_DIR="/mnt/ruyi-cn04-tiny"
TINY_ROOT="${TINY_DIR}/root"
TINY_RUN="${TINY_DIR}/run"

function cleanup_all() {
    podman rm -f ruyi-cn04-check >/dev/null 2>&1
    if mountpoint -q "${TINY_DIR}" 2>/dev/null; then
        umount -l "${TINY_DIR}" >/dev/null 2>&1
    fi
    rmdir "${TINY_DIR}" >/dev/null 2>&1
    podman rmi -f "${IMAGE}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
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

    timeout 300 podman pull "${IMAGE}" >"${TEST_DIR}/pull.log" 2>&1
    pull_pre_rc=$?
    LOG_INFO "podman pull ${IMAGE} rc=${pull_pre_rc}; output tail: $(tail -n 5 "${TEST_DIR}/pull.log" | tr '\n' ' | ')"
    if [ "${pull_pre_rc}" -ne 0 ] || ! podman image exists "${IMAGE}"; then
        LOG_ERROR "基础镜像拉取失败（网络或 registry）：rc=${pull_pre_rc} tail=$(tail -n 20 "${TEST_DIR}/pull.log")"
        exit 1
    fi

    # 构造大于 1M 的真实镜像归档（md 前置条件 3），用于触发 tmpfs 空间不足。
    timeout 300 podman save -o "${HUGE_TAR}" "${IMAGE}" >"${TEST_DIR}/save.log" 2>&1
    save_rc=$?
    archive_size=$(stat -c '%s' "${HUGE_TAR}" 2>/dev/null)
    LOG_INFO "podman save rc=${save_rc} size=${archive_size:-0}; output tail: $(tail -n 5 "${TEST_DIR}/save.log" | tr '\n' ' | ')"
    if [ "${save_rc}" -ne 0 ] || [ -z "${archive_size}" ] || [ "${archive_size}" -le 1048576 ]; then
        LOG_ERROR "镜像归档构造失败或不足 1M：rc=${save_rc} size=${archive_size:-0} log=$(tail -n 20 "${TEST_DIR}/save.log")"
        exit 1
    fi

    mkdir -p "${TINY_DIR}" "${TINY_ROOT}" "${TINY_RUN}"
    mount -t tmpfs -o size=1M tmpfs "${TINY_DIR}" >"${TEST_DIR}/mount.log" 2>&1
    if [ $? -ne 0 ] || [ "$(findmnt -n -o FSTYPE "${TINY_DIR}" 2>/dev/null)" != "tmpfs" ]; then
        LOG_ERROR "1M tmpfs 挂载失败：$(cat "${TEST_DIR}/mount.log")"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1 (md step 1): wrong credentials fail with 125 and an auth/network error.
    timeout 180 podman pull --creds "${BAD_USER}:${BAD_PASS}" "${PRIVATE_IMAGE}" \
        >"${TEST_DIR}/pull-auth.log" 2>&1
    auth_rc=$?
    LOG_INFO "pull wrong creds rc=${auth_rc}; output tail: $(tail -n 8 "${TEST_DIR}/pull-auth.log" | tr '\n' ' | ')"
    test "${auth_rc}" -eq 125 &&
        grep -qiE 'unauthorized|authentication|denied|forbidden|no such host|connection refused|i/o timeout|TLS handshake|dial tcp' "${TEST_DIR}/pull-auth.log"
    CHECK_RESULT $? 0 0 "错误凭据拉取未按预期失败：rc=${auth_rc} expected=125 tail=$(tail -n 20 "${TEST_DIR}/pull-auth.log")"

    # Expected result 2 (md step 2): a missing tag fails with 125 and a repository-layer manifest error.
    timeout 180 podman pull "${MISSING_TAG}" >"${TEST_DIR}/pull-tag.log" 2>&1
    tag_rc=$?
    LOG_INFO "pull missing tag rc=${tag_rc}; output tail: $(tail -n 8 "${TEST_DIR}/pull-tag.log" | tr '\n' ' | ')"
    test "${tag_rc}" -eq 125 && grep -qi 'manifest unknown' "${TEST_DIR}/pull-tag.log" &&
        ! grep -qiE 'no such host|connection refused|i/o timeout|dial tcp' "${TEST_DIR}/pull-tag.log"
    CHECK_RESULT $? 0 0 "不存在标签未按仓库层错误失败：rc=${tag_rc} expected=125 tail=$(tail -n 20 "${TEST_DIR}/pull-tag.log")"

    # Expected result 3 (md step 3): the 1M tmpfs import fails with 125 and no space left on device.
    tiny_fs=$(findmnt -n -o FSTYPE "${TINY_DIR}" 2>/dev/null)
    timeout 180 podman --storage-driver vfs --root "${TINY_ROOT}" --runroot "${TINY_RUN}" \
        import "${HUGE_TAR}" ruyi/huge:1 >"${TEST_DIR}/import.log" 2>&1
    import_rc=$?
    LOG_INFO "tiny tmpfs=${tiny_fs} import rc=${import_rc}; output tail: $(tail -n 8 "${TEST_DIR}/import.log" | tr '\n' ' | ')"
    test "${tiny_fs}" = "tmpfs" && test "${import_rc}" -eq 125 &&
        grep -qi 'no space left on device' "${TEST_DIR}/import.log"
    CHECK_RESULT $? 0 0 "空间不足导入未按预期失败：fs='${tiny_fs}' rc=${import_rc} expected=125 tail=$(tail -n 20 "${TEST_DIR}/import.log")"

    # Expected result 4 (md step 4): no leftover containers, the existing image is intact and runs natively.
    podman ps -a --format '{{.Names}}' >"${TEST_DIR}/ps-a.log" 2>&1
    residue=$(grep -c '^ruyi-cn04' "${TEST_DIR}/ps-a.log")
    podman image exists "${IMAGE}"
    exists_rc=$?
    host_arch=$(uname -m)
    timeout 120 podman run --rm --name ruyi-cn04-check "${IMAGE}" uname -m >"${TEST_DIR}/uname.log" 2>&1
    run_rc=$?
    container_arch=$(tr -d '\r' <"${TEST_DIR}/uname.log" | tail -n 1)
    LOG_INFO "host_arch=${host_arch} container_arch=${container_arch} exists_rc=${exists_rc} run_rc=${run_rc}"
    test "${residue}" -eq 0 && test "${exists_rc}" -eq 0 && test "${run_rc}" -eq 0 &&
        test "${container_arch}" = "${host_arch}"
    CHECK_RESULT $? 0 0 "失败后资源状态异常：residue=${residue} exists_rc=${exists_rc} run_rc=${run_rc} container_arch='${container_arch}' host_arch='${host_arch}' tail=$(tail -n 10 "${TEST_DIR}/uname.log")"

    # Expected result 5 (md step 5): the tmpfs is unmounted and the mount point is removed.
    umount "${TINY_DIR}"
    umount_rc=$?
    LOG_INFO "cleanup state after umount: $(ls -la "${TINY_DIR}" 2>&1 | head -n 10)"
    test "${umount_rc}" -eq 0 && test -z "$(findmnt -n "${TINY_DIR}" 2>/dev/null)"
    CHECK_RESULT $? 0 0 "tmpfs 卸载失败：umount_rc=${umount_rc} mount=$(findmnt -n "${TINY_DIR}" 2>/dev/null)"
    # umount 之后目录里可能仍有残留内容，rmdir 此时必然返回 1；判据应是
    # “挂载点已不存在”，因此先 rm -rf 清残留，再判目标是否还在。
    rm -rf "${TINY_DIR}"
    [ ! -e "${TINY_DIR}" ]
    CHECK_RESULT $? 0 0 "tmpfs mount point still exists after cleanup: $(ls -ld "${TINY_DIR}" 2>&1)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_all
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
