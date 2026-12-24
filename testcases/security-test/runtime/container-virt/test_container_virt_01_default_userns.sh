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
# @Desc      :   Security test: container default user namespace mode is taken from the effective value (identity uid_map, not rootless)
# @TC        :   TC-SEC-CV-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/runtime/container-virt/container_virt_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_container_virt_01_default_userns"
CONTAINER=""
TAG=""

# 判据（取生效值，不读 storage.conf 文本当结论）：
#   A `podman info --format '{{.Host.Security.Rootless}}'` 必须是 false：
#     rootful 才有"容器 root = 宿主 root(userns=host)"这一默认口径；
#   B 默认参数起一个容器，容器内 `/proc/self/uid_map` 必须是恒等映射
#     `0 0 4294967295`（即 userns=host，没有额外嵌套用户命名空间）。
#   storage.conf 的 driver/graphroot 与 podman info 的实采值一并打印作证据。
# rootless 机器上"rootful 默认 userns"根本不可能具备 → LOG_WARN + exit 255。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    cv_require_podman "${TEST_DIR}/podman_info.txt"
    TAG="01_$$_${RANDOM}"
    CONTAINER="sec-cv-${TAG}"
    cv_prepare_image "${TEST_DIR}" "${TAG}"
    cv_require_container_fixture "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rootless=$(cv_podman info --format '{{.Host.Security.Rootless}}' 2>"${TEST_DIR}/rootless.err" | tr -d '[:space:]')
    LOG_INFO "podman info Rootless='${rootless}'"
    if [ "${rootless}" = "true" ]; then
        LOG_WARN "skip_reason=podman-rootless"
        LOG_WARN "当前 podman 以 rootless 运行, 'rootful 默认 userns' 在本机不可能具备; 实测 Rootless=${rootless}"
        exit 255
    fi

    storage_conf=$(timeout 30 rpm -ql containers-common 2>/dev/null | grep -E '/containers/storage\.conf$' | head -n 1)
    [ -n "${storage_conf}" ] && [ -r "${storage_conf}" ] || storage_conf="/etc/containers/storage.conf"
    conf_driver=$(timeout 10 awk -F'[[:space:]]*=[[:space:]]*' '/^[[:space:]]*driver[[:space:]]*=/ { gsub(/"/, "", $2); print $2; exit }' "${storage_conf}" 2>/dev/null)
    conf_graphroot=$(timeout 10 awk -F'[[:space:]]*=[[:space:]]*' '/^[[:space:]]*graphroot[[:space:]]*=/ { gsub(/"/, "", $2); print $2; exit }' "${storage_conf}" 2>/dev/null)
    eff_driver=$(cv_podman info --format '{{.Store.GraphDriverName}}' 2>/dev/null | tr -d '[:space:]')
    eff_graphroot=$(cv_podman info --format '{{.Store.GraphRoot}}' 2>/dev/null | tr -d '[:space:]')
    LOG_INFO "storage.conf=${storage_conf} 配置 driver='${conf_driver}' graphroot='${conf_graphroot}'; 生效 driver='${eff_driver}' graphroot='${eff_graphroot}'"

    cv_podman run --rm --network=none --name "${CONTAINER}" "${CV_IMAGE}" /bin/cat /proc/self/uid_map >"${TEST_DIR}/uid_map.txt" 2>"${TEST_DIR}/run.err"
    run_rc=$?
    uid_map=$(tr '\n' '|' <"${TEST_DIR}/uid_map.txt" | head -c 200)
    LOG_INFO "容器内 uid_map rc=${run_rc}: '${uid_map}'"

    identity=1
    if [ "${run_rc}" -ne 0 ]; then
        identity=0
        LOG_ERROR "容器启动失败: podman run rc=${run_rc} (期望 0); stderr: $(tr '\n' '|' <"${TEST_DIR}/run.err" | head -c 500)"
    else
        # 恒等映射的形态: "0 0 4294967295" (内核用 2^32-1 表示不限长度)。
        timeout 10 awk 'NF == 3 && $1 == 0 && $2 == 0 && $3 == 4294967295 { found = 1 } END { exit !found }' "${TEST_DIR}/uid_map.txt"
        if [ $? -ne 0 ]; then
            identity=0
            LOG_ERROR "默认 userns 非 host: 容器内 uid_map='${uid_map}' (期望含 '0 0 4294967295'); Rootless='${rootless}'"
        fi
    fi

    [ "${rootless}" = "false" ] && [ "${identity}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=容器默认 userns expected rootless=false 且 uid_map 恒等(0 0 4294967295) actual rootless='${rootless}' uid_map='${uid_map}' (storage 生效 driver='${eff_driver}' graphroot='${eff_graphroot}')" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cv_cleanup "${CONTAINER}" "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
