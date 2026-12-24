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
# @Desc      :   Security test: a container cannot see the host root filesystem through /proc/1/root
# @TC        :   TC-SEC-CV-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/runtime/container-virt/container_virt_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_container_virt_07_host_root_invisible"
CONTAINER=""
TAG=""

# 判据（inode 对照，不做内容猜测）：
#   * 容器内 `/`（= /proc/1/root 的目标）的 inode 必须与宿主 `/` 的 inode 不同；
#   * 容器内若能读到 `/proc/1/root/etc/shadow`，它的 inode 必须与宿主 /etc/shadow 不同；
#     宿主 /etc/shadow 存在而容器镜像里没有，正常形态是"不存在"。
# 两个 inode 都相同 = 容器通过 /proc/1/root 看到了宿主根文件系统（判红）。
# 镜像为本地最小 rootfs（无 /etc/shadow），因此"存在且同 inode"才是宿主泄漏的证据。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    cv_require_podman "${TEST_DIR}/podman_info.txt"
    TAG="07_$$_${RANDOM}"
    CONTAINER="sec-cv-${TAG}"
    cv_prepare_image "${TEST_DIR}" "${TAG}"
    cv_require_container_fixture "${TEST_DIR}"

    cat >"${TEST_DIR}/probe.sh" <<'EOF'
#!/bin/sh
printf 'root_inode=%s\n' "$(stat -c %i / 2>/dev/null)"
if [ -e /proc/1/root/etc/shadow ]; then
    printf 'shadow_inode=%s\n' "$(stat -c %i /proc/1/root/etc/shadow 2>/dev/null)"
else
    printf 'shadow_inode=absent\n'
fi
printf 'proc1_root=%s\n' "$(readlink /proc/1/root 2>/dev/null)"
EOF
    timeout 10 chmod 0755 "${TEST_DIR}/probe.sh"

    # 本用例的实测依赖 `-v` 把宿主探针送进容器 + 容器内 stat/readlink 可用。
    # 这条 podman run 探测失败 → 夹具不可用，跳过而不是判红。
    cv_podman run --rm --network=none -v "${TEST_DIR}/probe.sh:/probe.sh:ro" \
        "${CV_IMAGE}" /bin/sh /probe.sh >"${TEST_DIR}/mount_fixture.out" 2>"${TEST_DIR}/mount_fixture.err"
    fixture_rc=$?
    fixture_root=$(sed -n 's/^root_inode=//p' "${TEST_DIR}/mount_fixture.out" | head -n 1)
    if [ "${fixture_rc}" -ne 0 ] || [ -z "${fixture_root}" ]; then
        LOG_WARN "skip_reason=container-fixture-broken"
        LOG_WARN "podman run 探测失败: -v 挂载后 /bin/sh /probe.sh rc=${fixture_rc} (期望 rc=0 且 root_inode 非空, 实测 '${fixture_root}'); stdout: $(tr '\n' '|' <"${TEST_DIR}/mount_fixture.out" | head -c 200); stderr 原文: $(tr '\n' '|' <"${TEST_DIR}/mount_fixture.err" | head -c 400)"
        exit 255
    fi
    LOG_INFO "夹具前置探测通过: -v 挂载后容器内可 stat/ 取 inode (root_inode=${fixture_root})"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    host_root_inode=$(timeout 10 stat -c '%i' / 2>"${TEST_DIR}/host.err")
    host_shadow_inode=$(timeout 10 stat -c '%i' /etc/shadow 2>/dev/null)
    LOG_INFO "宿主 / inode=${host_root_inode} /etc/shadow inode='${host_shadow_inode:-<absent>}'"

    cv_podman run --rm --network=none --name "${CONTAINER}" -v "${TEST_DIR}/probe.sh:/probe.sh:ro" \
        "${CV_IMAGE}" /bin/sh /probe.sh >"${TEST_DIR}/probe.out" 2>"${TEST_DIR}/run.err"
    run_rc=$?
    LOG_INFO "podman run rc=${run_rc}; stderr: $(tr '\n' '|' <"${TEST_DIR}/run.err" | head -c 400)"
    LOG_INFO "容器内探针输出: $(tr '\n' '|' <"${TEST_DIR}/probe.out" | head -c 400)"

    c_root_inode=$(timeout 10 sed -n 's/^root_inode=//p' "${TEST_DIR}/probe.out" | head -n 1)
    c_shadow_inode=$(timeout 10 sed -n 's/^shadow_inode=//p' "${TEST_DIR}/probe.out" | head -n 1)
    c_proc1_root=$(timeout 10 sed -n 's/^proc1_root=//p' "${TEST_DIR}/probe.out" | head -n 1)

    leaked=0
    if [ "${run_rc}" -ne 0 ] || [ -z "${c_root_inode}" ]; then
        leaked=1
        LOG_ERROR "取值失败: 容器内取不到 / 的 inode (期望 rc=0 且 root_inode 非空, 实测 rc=${run_rc} '${c_root_inode}'); 输出: $(tr '\n' '|' <"${TEST_DIR}/probe.out" | head -c 300)"
    elif [ "${c_root_inode}" = "${host_root_inode}" ]; then
        leaked=1
        LOG_ERROR "宿主根可见: 容器内 / inode=${c_root_inode} 与宿主 / inode=${host_root_inode} 相同 (/proc/1/root -> ${c_proc1_root})"
    fi
    if [ -n "${c_shadow_inode}" ] && [ "${c_shadow_inode}" != "absent" ] && [ -n "${host_shadow_inode}" ] && [ "${c_shadow_inode}" = "${host_shadow_inode}" ]; then
        leaked=1
        LOG_ERROR "宿主 /etc/shadow 可见: 容器内 inode=${c_shadow_inode} 与宿主 inode=${host_shadow_inode} 相同 (/proc/1/root -> ${c_proc1_root})"
    fi

    [ "${leaked}" -eq 0 ] && [ -n "${c_root_inode}" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=/proc/1/root 下的宿主根 expected 容器内 / inode != 宿主 inode 且宿主 /etc/shadow 不同源 actual 容器 / inode='${c_root_inode}' 宿主 / inode='${host_root_inode}' 容器 shadow='${c_shadow_inode}' 宿主 shadow='${host_shadow_inode:-<absent>}' proc1_root='${c_proc1_root}' run_rc=${run_rc}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cv_cleanup "${CONTAINER}" "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
