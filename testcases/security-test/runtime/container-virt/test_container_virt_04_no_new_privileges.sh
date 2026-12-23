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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: containers default to no-new-privileges, so a setuid-root helper cannot elevate euid inside
# @TC        :   TC-SEC-CV-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/runtime/container-virt/container_virt_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_container_virt_04_no_new_privileges"
CONTAINER=""
TAG=""

# 判据（行为验证，容器内实测）：
#   镜像里自带 setuid-root 的 /usr/bin/esc-id（由宿主 /usr/bin/id 复制后 chmod 4755），
#   以非特权用户 65534 运行：
#   * 对照 `--security-opt no-new-privileges=false`：`esc-id -u` 必须打印 0（提权可用）；
#   * 默认参数（不加任何 security-opt）：`esc-id -u` 必须**不是** 0。
# 对照提不起来说明环境（rootless podman / nosuid 挂载）根本不能做这个实验 →
#   rootless 直接 exit 255；对照失败但非 rootless 时判红并打印证据。
# 默认参数下仍能提权到 0 = 默认没开 no-new-privileges（判红，属产品缺口）。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    cv_require_podman "${TEST_DIR}/podman_info.txt"
    TAG="04_$$_${RANDOM}"
    CONTAINER="sec-cv-${TAG}"
    cv_prepare_image "${TEST_DIR}" "${TAG}" "id"
    LOG_INFO "镜像内 setuid helper: $(timeout 10 stat -c '%a %U:%G %n' "${CV_ROOTFS}/usr/bin/esc-id" 2>&1 | tr '\n' '|')"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rootless=$(cv_podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null | tr -d '[:space:]')
    if [ "${rootless}" = "true" ]; then
        LOG_WARN "skip_reason=podman-rootless"
        LOG_WARN "rootless podman 下容器内 setuid 到 uid 0 不可能成立, 无法构造 no-new-privileges 的对照; 实测 Rootless=${rootless}"
        exit 255
    fi

    # 先确认镜像里的 setuid 位还在（import 丢位会让后面的对照失败，必须能区分）。
    mode_in_image=$(cv_podman run --rm --network=none --name "${CONTAINER}" "${CV_IMAGE}" /bin/stat -c %a /usr/bin/esc-id 2>"${TEST_DIR}/mode.err" | tr -d '[:space:]')
    LOG_INFO "容器内 /usr/bin/esc-id mode='${mode_in_image}' (期望 4755); stderr: $(tr '\n' '|' <"${TEST_DIR}/mode.err" | head -c 300)"
    if [ "${mode_in_image}" != "4755" ]; then
        LOG_ERROR "前置校验失败: 镜像内 esc-id 的 setuid 位丢失 (期望 mode=4755, 实测 '${mode_in_image}'), 无法做提权对照"
        exit 1
    fi

    cv_podman run --rm --network=none --name "${CONTAINER}" --user 65534:65534 \
        --security-opt no-new-privileges=false "${CV_IMAGE}" /usr/bin/esc-id -u >"${TEST_DIR}/control.txt" 2>"${TEST_DIR}/control.err"
    control_rc=$?
    control_euid=$(head -n 1 "${TEST_DIR}/control.txt" | tr -d '[:space:]')

    cv_podman run --rm --network=none --name "${CONTAINER}" --user 65534:65534 \
        "${CV_IMAGE}" /usr/bin/esc-id -u >"${TEST_DIR}/default.txt" 2>"${TEST_DIR}/default.err"
    default_rc=$?
    default_euid=$(head -n 1 "${TEST_DIR}/default.txt" | tr -d '[:space:]')

    LOG_INFO "对照(no-new-privileges=false) euid='${control_euid}' rc=${control_rc}; 默认参数 euid='${default_euid}' rc=${default_rc}"
    LOG_INFO "生效口径: podman run --security-opt 未指定时, 容器内 setuid 结果见上; podman info 片段: $(cv_podman info --format '{{.Host.Security.Rootless}} {{.Host.OCIRuntime.Name}}' 2>/dev/null | tr '\n' '|')"

    if [ "${control_euid}" != "0" ]; then
        LOG_ERROR "对照失败: no-new-privileges=false 时 setuid 仍未提权 (期望 euid=0, 实测 '${control_euid}' rc=${control_rc}); stderr: $(tr '\n' '|' <"${TEST_DIR}/control.err" | head -c 400)"
    fi
    if [ "${default_euid}" = "0" ]; then
        LOG_ERROR "默认未开 no-new-privileges: 容器内 setuid 把 euid 提到 0 (期望非 0, 容器以 uid 65534 运行); 如需确认: podman run --security-opt no-new-privileges=true 时实测 euid=$(cv_podman run --rm --network=none --user 65534:65534 --security-opt no-new-privileges=true "${CV_IMAGE}" /usr/bin/esc-id -u 2>/dev/null | head -n 1 | tr -d '[:space:]')"
    fi

    [ "${control_rc}" -eq 0 ] && [ "${control_euid}" = "0" ] && [ "${default_rc}" -eq 0 ] && [ -n "${default_euid}" ] && [ "${default_euid}" != "0" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=容器默认 no-new-privileges expected 默认参数下 setuid 不提权 (对照 euid=0) actual 默认 euid='${default_euid}' (rc=${default_rc})" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cv_cleanup "${CONTAINER}" "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
