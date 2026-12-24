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
# @Desc      :   Security test: container default capabilities exclude CAP_SYS_ADMIN (CapEff read inside the container)
# @TC        :   TC-SEC-CV-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/runtime/container-virt/container_virt_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_container_virt_03_capabilities"
CONTAINER=""
TAG=""
CAP_SYS_ADMIN_BIT=21

# 判据（容器内实测，不读 podman 配置文件）：
#   默认参数起容器，读容器内 `/proc/self/status` 的 CapEff，bit21（CAP_SYS_ADMIN）
#   必须为 0。同时打印 CapBnd（上限集）与 CapPrm，便于区分"上限就给了"和
#   "上限有但当前没生效"两种形态。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    cv_require_podman "${TEST_DIR}/podman_info.txt"
    TAG="03_$$_${RANDOM}"
    CONTAINER="sec-cv-${TAG}"
    cv_prepare_image "${TEST_DIR}" "${TAG}"
    cv_require_container_fixture "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cv_podman run --rm --network=none --name "${CONTAINER}" "${CV_IMAGE}" /bin/cat /proc/self/status >"${TEST_DIR}/status.txt" 2>"${TEST_DIR}/run.err"
    run_rc=$?
    LOG_INFO "podman run rc=${run_rc}; stderr: $(tr '\n' '|' <"${TEST_DIR}/run.err" | head -c 400)"

    cap_eff=$(timeout 10 awk '$1 == "CapEff:" { print $2; exit }' "${TEST_DIR}/status.txt" 2>/dev/null)
    cap_bnd=$(timeout 10 awk '$1 == "CapBnd:" { print $2; exit }' "${TEST_DIR}/status.txt" 2>/dev/null)
    cap_prm=$(timeout 10 awk '$1 == "CapPrm:" { print $2; exit }' "${TEST_DIR}/status.txt" 2>/dev/null)
    LOG_INFO "容器内 CapEff='${cap_eff}' CapBnd='${cap_bnd}' CapPrm='${cap_prm}'"

    has_admin=1
    case "${cap_eff}" in
        '' | *[!0-9a-fA-F]*)
            LOG_ERROR "取值失败: 读不到容器内 CapEff (期望 /proc/self/status 含 CapEff 行, 实测 rc=${run_rc} '${cap_eff}'); status 片段: $(grep -E '^Cap' "${TEST_DIR}/status.txt" 2>/dev/null | tr '\n' '|' | head -c 300)"
            ;;
        *)
            eff_dec=$((16#${cap_eff}))
            has_admin=$(( (eff_dec >> CAP_SYS_ADMIN_BIT) & 1 ))
            ;;
    esac
    if [ "${has_admin}" -ne 0 ] && [ -n "${cap_eff}" ]; then
        LOG_ERROR "容器内 capability 未收敛: CapEff=${cap_eff} 含 CAP_SYS_ADMIN (bit${CAP_SYS_ADMIN_BIT}=1, 期望 0); CapBnd='${cap_bnd}'"
    fi

    [ "${run_rc}" -eq 0 ] && [ -n "${cap_eff}" ] && [ "${has_admin}" -eq 0 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=容器内 CapEff expected 不含 CAP_SYS_ADMIN actual CapEff='${cap_eff}' (bit21=${has_admin}) CapBnd='${cap_bnd}' CapPrm='${cap_prm}' run_rc=${run_rc}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cv_cleanup "${CONTAINER}" "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
