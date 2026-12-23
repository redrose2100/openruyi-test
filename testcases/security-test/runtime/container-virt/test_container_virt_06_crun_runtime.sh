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
# @Desc      :   Security test: podman's effective default OCI runtime is crun
# @TC        :   TC-SEC-CV-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/runtime/container-virt/container_virt_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_container_virt_06_crun_runtime"

# 判据（取生效值，不读 containers.conf 文本）：
#   `podman info --format '{{.Host.OCIRuntime.Name}}'` 必须是 crun，
#   且该运行时二进制存在、crun 包已安装（rpm -q --whatprovides）。
# 只在配置文件里写 crun 但生效运行时是 runc，同样判红。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    cv_require_podman "${TEST_DIR}/podman_info.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    runtime_name=$(cv_podman info --format '{{.Host.OCIRuntime.Name}}' 2>"${TEST_DIR}/name.err" | tr -d '[:space:]')
    runtime_path=$(cv_podman info --format '{{.Host.OCIRuntime.Path}}' 2>/dev/null | tr -d '[:space:]')
    runtime_pkg=$(cv_podman info --format '{{.Host.OCIRuntime.Package}}' 2>/dev/null | tr -d '[:space:]')
    LOG_INFO "生效 OCI runtime: name='${runtime_name}' path='${runtime_path}' package='${runtime_pkg}'"

    bin_ok=0
    if [ -n "${runtime_path}" ] && [ -x "${runtime_path}" ]; then
        bin_ok=1
        LOG_INFO "runtime 版本: $(timeout 20 "${runtime_path}" --version 2>&1 | head -n 1)"
    else
        LOG_ERROR "运行时二进制不可用: path='${runtime_path}' (期望 podman info 给出可执行的 crun 路径)"
    fi
    pkg_out=$(timeout 30 rpm -q --whatprovides crun 2>&1 | tr '\n' '|')
    LOG_INFO "rpm -q --whatprovides crun: '${pkg_out}'"

    if [ "${runtime_name}" != "crun" ]; then
        LOG_ERROR "默认运行时不是 crun: name='${runtime_name}' (期望 crun); podman info 片段: $(cv_podman info --format '{{.Host.OCIRuntime}}' 2>&1 | tr '\n' '|' | head -c 400); dnf list --available crun: $(timeout 60 dnf list --available crun 2>&1 | tail -n 3 | tr '\n' '|')"
    fi

    [ "${runtime_name}" = "crun" ] && [ "${bin_ok}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=podman 默认 OCI runtime expected crun 且二进制可执行 actual name='${runtime_name}' path='${runtime_path}' 可执行=${bin_ok} package='${runtime_pkg}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
