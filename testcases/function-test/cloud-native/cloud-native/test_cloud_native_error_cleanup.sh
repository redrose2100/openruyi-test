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
source "${OET_PATH}/testcases/function-test/cloud-native/common/cn_fixture.sh"

TEST_DIR="/tmp/oe_test_cloud_native_errors"
# 本用例测的是 registry 的报错语义（401 / 仓库层缺 tag），地基是环境提供的 registry
# 与本地基础镜像，不再硬编码 docker.io / registry.redhat.io。两者缺一即按夹具缺口 skip。
CN_BASE_IMAGE="${CN_BASE_IMAGE:-localhost/openruyi-ci/base:latest}"
CN_REGISTRY="${CN_REGISTRY:-}"
CN_REGISTRY_REPO="${CN_REGISTRY_REPO:-library/alpine}"
CN_REGISTRY_PRIVATE_REPO="${CN_REGISTRY_PRIVATE_REPO:-library/private-probe}"
CASE_IMAGE="localhost/ruyi-cn04-image:1"
CANARY="ruyi-cn04-canary"
BAD_USER="ruyi-no-such-user"
BAD_PASS="RuyiBadPass0000"
HUGE_TAR="${TEST_DIR}/huge-image.tar"
TINY_DIR="/mnt/ruyi-cn04-tiny"
TINY_ROOT="${TINY_DIR}/root"
TINY_RUN="${TINY_DIR}/run"
# 传输层失败标记：用来把"连不上/解析不了/超时"和"registry 真的回答了"分开。
TRANSPORT_ERR_RE='connection refused|connection timed out|no route to host|network is unreachable|could not resolve host|i/o timeout|TLS handshake|dial tcp|temporary failure in name resolution'
# 认证类错误：401/403 一类，必须由 registry 自己给出。
AUTH_ERR_RE='unauthorized|authentication required|denied|forbidden'

function cleanup_all() {
    podman rm -f "${CANARY}" >/dev/null 2>&1
    if mountpoint -q "${TINY_DIR}" 2>/dev/null; then
        umount -l "${TINY_DIR}" >/dev/null 2>&1
    fi
    rmdir "${TINY_DIR}" >/dev/null 2>&1
    podman rmi -f "${CASE_IMAGE}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
}

# registry 是否可达：先证明能建 TCP 连接，否则"错误凭据被拒"在离线环境里恒真。
function registry_reachable() {
    local host=${CN_REGISTRY%%/*}
    local port=443
    case "${host}" in
    *:*) port=${host##*:}; host=${host%:*} ;;
    esac
    timeout 10 bash -c "exec 3<>/dev/tcp/${host}/${port}" >/dev/null 2>&1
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
    if [ -z "${CN_REGISTRY}" ]; then
        LOG_WARN "skip[no-registry] CN_REGISTRY is empty; 401/manifest-unknown 语义需要一个测试用 registry（例如 CN_REGISTRY=registry.internal:5000 CN_REGISTRY_REPO=library/alpine）"
        exit 255
    fi
    if ! registry_reachable; then
        LOG_WARN "skip[registry-unreachable] CN_REGISTRY=${CN_REGISTRY} 建不起 TCP 连接：'认证失败'与'解析失败'无法区分，不在此判定"
        exit 255
    fi
    podman rmi -f "${CASE_IMAGE}" >/dev/null 2>&1
    podman tag "${CN_BASE_IMAGE}" "${CASE_IMAGE}"
    tag_rc=$?
    test "${tag_rc}" -eq 0 && podman image exists "${CASE_IMAGE}"
    CHECK_RESULT $? 0 0 "cannot derive ${CASE_IMAGE} from ${CN_BASE_IMAGE}: rc=${tag_rc}"
    probe_out=$(podman run --rm "${CASE_IMAGE}" /bin/sh -c 'for t in sh uname; do command -v "$t" >/dev/null 2>&1 || printf "%s " "$t"; done' 2>"${TEST_DIR}/probe.log")
    probe_rc=$?
    if [ "${probe_rc}" -ne 0 ]; then
        LOG_ERROR "fixture: 镜像内 /bin/sh 无法执行（rc=${probe_rc}）：$(tail -n 3 "${TEST_DIR}/probe.log" | tr '\n' '|')"
        exit 1
    fi
    if [ -n "${probe_out}" ]; then
        LOG_ERROR "fixture: 镜像内缺少命令:${probe_out}"
        exit 1
    fi

    # 构造大于 1M 的真实镜像归档（md 前置条件 3），用于触发 tmpfs 空间不足。
    timeout 300 podman save -o "${HUGE_TAR}" "${CASE_IMAGE}" >"${TEST_DIR}/save.log" 2>&1
    save_rc=$?
    archive_size=$(stat -c '%s' "${HUGE_TAR}" 2>/dev/null)
    LOG_INFO "podman save rc=${save_rc} size=${archive_size:-0}; output tail: $(tail -n 5 "${TEST_DIR}/save.log" | tr '\n' '|')"
    if [ "${save_rc}" -ne 0 ] || [ -z "${archive_size}" ]; then
        LOG_ERROR "镜像归档构造失败：rc=${save_rc} size=${archive_size:-0} log=$(tail -n 20 "${TEST_DIR}/save.log")"
        exit 1
    fi
    # 归档必须大于 1M，否则 1M tmpfs 塞得下，ENOSPC 判据永远触发不了 —— 这是夹具缺口。
    if [ "${archive_size}" -le 1048576 ]; then
        LOG_WARN "skip[image-too-small] ${CN_BASE_IMAGE} 归档只有 ${archive_size} 字节，<=1M 无法触发 tmpfs ENOSPC"
        exit 255
    fi

    mkdir -p "${TINY_DIR}"
    mount -t tmpfs -o size=1M tmpfs "${TINY_DIR}" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    tiny_fs=$(findmnt -n -o FSTYPE "${TINY_DIR}" 2>/dev/null)
    test "${mount_rc}" -eq 0 && test "${tiny_fs}" = "tmpfs"
    CHECK_RESULT $? 0 0 "1M tmpfs 挂载失败：rc=${mount_rc} fstype='${tiny_fs}' log=$(cat "${TEST_DIR}/mount.log")"
    if [ "${tiny_fs}" != "tmpfs" ]; then
        LOG_ERROR "the 1M tmpfs under ${TINY_DIR} is not in place, the ENOSPC check cannot run"
        exit 1
    fi
    # 目录建在挂载之后，才真的落在 1M tmpfs 里（挂载前建会被 mount 覆盖掉）。
    mkdir -p "${TINY_ROOT}" "${TINY_RUN}"
    LOG_INFO "case image ${CASE_IMAGE} derived from ${CN_BASE_IMAGE}; registry ${CN_REGISTRY}; archive ${archive_size} bytes"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1 (md step 1): wrong credentials fail with 125 because the registry
    # answered 401/403. 判据：rc=125 + 认证类响应 + 不含传输层错误（前置已证明 registry 可达），
    # 网络不可达/超时不再能冒充"认证失败"。
    timeout 180 podman pull --creds "${BAD_USER}:${BAD_PASS}" "${CN_REGISTRY}/${CN_REGISTRY_PRIVATE_REPO}:latest" \
        >"${TEST_DIR}/pull-auth.log" 2>&1
    auth_rc=$?
    auth_hit=$(grep -ciE "${AUTH_ERR_RE}" "${TEST_DIR}/pull-auth.log")
    auth_transport=$(grep -ciE "${TRANSPORT_ERR_RE}" "${TEST_DIR}/pull-auth.log")
    LOG_INFO "pull wrong creds rc=${auth_rc} auth_hits=${auth_hit} transport_hits=${auth_transport}; output tail: $(tail -n 8 "${TEST_DIR}/pull-auth.log" | tr '\n' ' | ')"
    test "${auth_rc}" -eq 125 && test "${auth_hit}" -ge 1 && test "${auth_transport}" -eq 0
    CHECK_RESULT $? 0 0 "错误凭据拉取未按预期失败：rc=${auth_rc} expected=125 auth_hits=${auth_hit} transport_hits=${auth_transport} tail=$(tail -n 20 "${TEST_DIR}/pull-auth.log")"

    # Expected result 2 (md step 2): a missing tag fails with 125 at the repository layer.
    timeout 180 podman pull "${CN_REGISTRY}/${CN_REGISTRY_REPO}:ruyi-no-such-tag-0000" >"${TEST_DIR}/pull-tag.log" 2>&1
    tag_rc=$?
    tag_layer=$(grep -ciE 'manifest unknown|MANIFEST_UNKNOWN|NAME_UNKNOWN' "${TEST_DIR}/pull-tag.log")
    tag_transport=$(grep -ciE "${TRANSPORT_ERR_RE}" "${TEST_DIR}/pull-tag.log")
    tag_auth=$(grep -ciE "${AUTH_ERR_RE}" "${TEST_DIR}/pull-tag.log")
    LOG_INFO "pull missing tag rc=${tag_rc} layer_hits=${tag_layer} transport_hits=${tag_transport} auth_hits=${tag_auth}; output tail: $(tail -n 8 "${TEST_DIR}/pull-tag.log" | tr '\n' ' | ')"
    test "${tag_rc}" -eq 125 && test "${tag_layer}" -ge 1 &&
        test "${tag_transport}" -eq 0 && test "${tag_auth}" -eq 0
    CHECK_RESULT $? 0 0 "不存在标签未按仓库层错误失败：rc=${tag_rc} expected=125 layer_hits=${tag_layer} transport_hits=${tag_transport} auth_hits=${tag_auth} tail=$(tail -n 20 "${TEST_DIR}/pull-tag.log")"

    # Expected result 3 (md step 3): the 1M tmpfs import fails with 125 and no space left on device.
    tiny_fs=$(findmnt -n -o FSTYPE "${TINY_DIR}" 2>/dev/null)
    timeout 180 podman --storage-driver vfs --root "${TINY_ROOT}" --runroot "${TINY_RUN}" \
        import "${HUGE_TAR}" ruyi/huge:1 >"${TEST_DIR}/import.log" 2>&1
    import_rc=$?
    import_enospc=$(grep -ci 'no space left on device' "${TEST_DIR}/import.log")
    LOG_INFO "tiny tmpfs=${tiny_fs} import rc=${import_rc} enospc_hits=${import_enospc}; output tail: $(tail -n 8 "${TEST_DIR}/import.log" | tr '\n' ' | ')"
    test "${tiny_fs}" = "tmpfs" && test "${import_rc}" -eq 125 && test "${import_enospc}" -ge 1
    CHECK_RESULT $? 0 0 "空间不足导入未按预期失败：fs='${tiny_fs}' rc=${import_rc} expected=125 enospc_hits=${import_enospc} tail=$(tail -n 20 "${TEST_DIR}/import.log")"

    # Expected result 4 (md step 4): no leftover containers, the existing image is intact and runs natively.
    # 正对照：先建一个 canary 容器并证明 `podman ps -a` 能看到它，再用同一命令判
    # "失败操作没有留下 ruyi-cn04* 容器"；否则 podman ps 报错时 grep -c=0 恒真。
    podman create --name "${CANARY}" "${CASE_IMAGE}" /bin/sh -c true >"${TEST_DIR}/canary.log" 2>&1
    canary_create_rc=$?
    podman ps -a --format '{{.Names}}' >"${TEST_DIR}/ps-canary.log" 2>&1
    ps_canary_rc=$?
    grep -qx "${CANARY}" "${TEST_DIR}/ps-canary.log"
    canary_listed=$?
    test "${canary_create_rc}" -eq 0 && test "${ps_canary_rc}" -eq 0 && test "${canary_listed}" -eq 0
    CHECK_RESULT $? 0 0 "podman ps -a 看不到刚创建的 canary 容器：create_rc=${canary_create_rc} ps_rc=${ps_canary_rc} listed=${canary_listed} log=$(cat "${TEST_DIR}/canary.log") $(cat "${TEST_DIR}/ps-canary.log")"
    podman rm -f "${CANARY}" >/dev/null 2>&1
    podman ps -a --format '{{.Names}}' >"${TEST_DIR}/ps-a.log" 2>&1
    ps_rc=$?
    residue=$(grep -c '^ruyi-cn04' "${TEST_DIR}/ps-a.log")
    podman image exists "${CASE_IMAGE}"
    exists_rc=$?
    host_arch=$(uname -m)
    timeout 120 podman run --rm --name ruyi-cn04-check "${CASE_IMAGE}" uname -m >"${TEST_DIR}/uname.log" 2>&1
    run_rc=$?
    container_arch=$(tr -d '\r' <"${TEST_DIR}/uname.log" | tail -n 1)
    LOG_INFO "host_arch=${host_arch} container_arch=${container_arch} exists_rc=${exists_rc} run_rc=${run_rc} residue=${residue} ps_rc=${ps_rc}"
    test "${ps_rc}" -eq 0 && test "${residue}" -eq 0 && test "${exists_rc}" -eq 0 && test "${run_rc}" -eq 0 &&
        test "${container_arch}" = "${host_arch}"
    CHECK_RESULT $? 0 0 "失败后资源状态异常：ps_rc=${ps_rc} residue=${residue} exists_rc=${exists_rc} run_rc=${run_rc} container_arch='${container_arch}' host_arch='${host_arch}' tail=$(tail -n 10 "${TEST_DIR}/uname.log")"

    # Expected result 5 (md step 5): the tmpfs is unmounted and the mount point is removed.
    umount "${TINY_DIR}"
    umount_rc=$?
    test "${umount_rc}" -eq 0 && test -z "$(findmnt -n "${TINY_DIR}" 2>/dev/null)"
    CHECK_RESULT $? 0 0 "tmpfs 卸载失败：umount_rc=${umount_rc} mount=$(findmnt -n "${TINY_DIR}" 2>/dev/null)"
    # rmdir 会因为残留内容或仍被挂载而失败 —— 这是"挂载点真的没了"的可失败判据。
    rmdir "${TINY_DIR}"
    rmdir_rc=$?
    test "${rmdir_rc}" -eq 0
    CHECK_RESULT $? 0 0 "tmpfs mount point still exists after cleanup: rmdir_rc=${rmdir_rc} $(ls -ld "${TINY_DIR}" 2>&1)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_all
    cn_release_base_image
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
