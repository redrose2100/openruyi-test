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
# @Desc      :   Security test: SystemCallFilter=@system-service actually blocks a privileged syscall in a transient unit
# @TC        :   TC-SEC-RS-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/runtime/runtime-sandbox/runtime_sandbox_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_runtime_sandbox_01_syscall_filter"

# 判据（行为验证，不读 unit 文件文本）：
#   A 对照单元（同一命令、不加过滤）里 `chroot / /bin/true` 必须成功（rc=0），
#     说明这条命令在该机器/该内核上本来是可用的 —— 否则后面的失败不能归因于过滤；
#   B 过滤单元（SystemCallFilter=@system-service）里同一命令必须失败（rc≠0）。
# A 成立且 B 失败 = 过滤真实生效；B 仍成功 = @system-service 没拦住 chroot（判红）。
# 两个单元都在 post_test 里 stop + reset-failed。

UNIT_ALLOW=""
UNIT_FILTER=""

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    RS_OUT="${TEST_DIR}/unit.out"

    if ! command -v chroot >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "util-linux") || install_rc=$?
        if [ "${install_rc}" -ne 0 ]; then
            LOG_ERROR "前置校验失败: chroot 缺失且 DNF_INSTALL \"util-linux\" 未成功 (期望 rc=0, 实测 rc=${install_rc}); dnf list --available util-linux: $(timeout 60 dnf list --available util-linux 2>&1 | tail -n 5 | tr '\n' '|')"
            exit 1
        fi
    fi
    if ! command -v chroot >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: 装包后仍无 chroot (期望 util-linux 提供 /usr/sbin/chroot, 实测 command -v chroot 为空); dnf list --available util-linux: $(timeout 60 dnf list --available util-linux 2>&1 | tail -n 5 | tr '\n' '|')"
        exit 1
    fi
    rs_require_systemd
    UNIT_ALLOW=$(rs_new_unit rs01a)
    UNIT_FILTER=$(rs_new_unit rs01b)
    LOG_INFO "unit names: allow=${UNIT_ALLOW}.service filter=${UNIT_FILTER}.service"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rs_run_unit "${UNIT_ALLOW}" 60 -- chroot / /bin/true
    allow_rc=$(rs_effective_rc)
    allow_out=$(tr '\n' '|' <"${RS_OUT}" 2>/dev/null | head -c 400)

    rs_run_unit "${UNIT_FILTER}" 60 "SystemCallFilter=@system-service" -- chroot / /bin/true
    filter_rc=$(rs_effective_rc)
    filter_out=$(tr '\n' '|' <"${RS_OUT}" 2>/dev/null | head -c 400)

    LOG_INFO "对照(无过滤) chroot rc=${allow_rc} output='${allow_out}'"
    LOG_INFO "过滤(@system-service) chroot rc=${filter_rc} output='${filter_out}'"

    if [ "${allow_rc}" -ne 0 ]; then
        LOG_ERROR "对照失败: 不加过滤时 chroot 也失败 (rc=${allow_rc}), 无法把失败归因于 SystemCallFilter; 输出='${allow_out}'; unit: $(timeout 30 systemctl show -p Result -p ExecMainStatus -p CapabilityBoundingSet --value "${UNIT_ALLOW}.service" 2>&1 | tr '\n' '|')"
    fi
    if [ "${filter_rc}" -eq 0 ]; then
        LOG_ERROR "过滤未生效: SystemCallFilter=@system-service 下 chroot 仍成功 (rc=0), 输出='${filter_out}'; 该单元的 SystemCallFilter: $(timeout 30 systemctl show -p SystemCallFilter -p SystemCallErrorNumber -p Result --value "${UNIT_FILTER}.service" 2>&1 | tr '\n' '|')"
    fi

    [ "${allow_rc}" -eq 0 ] && [ "${filter_rc}" -ne 0 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=SystemCallFilter=@system-service 下的 chroot(2) expected 对照 rc=0 且 过滤后 rc!=0 actual 对照 rc=${allow_rc} 过滤 rc=${filter_rc}; 对照输出='${allow_out}'; 过滤输出='${filter_out}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rs_unit_cleanup "${UNIT_FILTER}"
    rs_unit_cleanup "${UNIT_ALLOW}"
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
