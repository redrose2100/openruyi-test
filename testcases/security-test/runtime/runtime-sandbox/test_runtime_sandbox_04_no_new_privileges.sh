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
# @Desc      :   Security test: NoNewPrivileges=yes stops a setuid-root helper from elevating euid inside a unit
# @TC        :   TC-SEC-RS-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/runtime/runtime-sandbox/runtime_sandbox_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_runtime_sandbox_04_no_new_privileges"
RAND_TAG="$$_${RANDOM}"
ESC_DIR="/var/tmp/sec_runtime_sandbox_04_${RAND_TAG}"
ESC_BIN="${ESC_DIR}/esc-id"
UNIT_NNP=""
UNIT_ALLOW=""
NOBODY_USER=""
NOBODY_UID=""

# 判据（行为验证，不读 unit 文件文本）：
#   单元以非特权用户（nobody）运行；先把 /usr/bin/id 复制到 /var/tmp 下并 chmod 4755，
#   让它是 setuid-root 二进制。`id -u` 打印的是**有效** UID（GNU coreutils 语义）：
#   * 对照单元（NoNewPrivileges=no）里必须是 0 —— 证明 setuid 提权在这台机器上本来可用；
#   * 被测单元（NoNewPrivileges=yes）里必须不是 0（等于 nobody 的 uid）。
# 对照都提不起来（例如根分区 nosuid）时判红并把挂载选项打进失败消息，
#   因为此时"没提权"不能归因于 NoNewPrivileges。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    RS_OUT="${TEST_DIR}/unit.out"

    local id_bin=""
    id_bin=$(command -v id 2>/dev/null)
    if [ -z "${id_bin}" ]; then
        install_rc=0
        (DNF_INSTALL "coreutils") || install_rc=$?
        id_bin=$(command -v id 2>/dev/null)
        if [ -z "${id_bin}" ]; then
            LOG_ERROR "前置校验失败: id 缺失且 DNF_INSTALL \"coreutils\" rc=${install_rc} (期望 command -v id 非空); dnf list --available coreutils: $(timeout 60 dnf list --available coreutils 2>&1 | tail -n 5 | tr '\n' '|')"
            exit 1
        fi
    fi
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 才能造 setuid 二进制并起 User= 单元 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi

    NOBODY_UID=$(getent passwd nobody 2>/dev/null | cut -d: -f3)
    if [ -n "${NOBODY_UID}" ]; then
        NOBODY_USER="nobody"
    else
        # 发行版没建 nobody 时退回字面 uid，仍能构造"非特权用户运行"的场景。
        NOBODY_USER="65534"
        NOBODY_UID="65534"
        LOG_WARN "未找到 nobody 账号, 退回 User=65534"
    fi
    if [ "${NOBODY_UID}" = "0" ]; then
        LOG_ERROR "前置校验失败: nobody 的 uid 为 0, 无法构造非特权单元 (期望非 0, 实测 0)"
        exit 1
    fi

    timeout 10 mkdir -p "${ESC_DIR}"
    timeout 10 chmod 0755 "${ESC_DIR}"
    timeout 10 cp -f "${id_bin}" "${ESC_BIN}"
    timeout 10 chown root:root "${ESC_BIN}"
    timeout 10 chmod 4755 "${ESC_BIN}"
    if [ ! -u "${ESC_BIN}" ]; then
        LOG_ERROR "前置校验失败: ${ESC_BIN} 未带上 setuid 位 (期望 mode 4755, 实测 $(timeout 10 stat -c '%a %U:%G' "${ESC_BIN}" 2>&1))"
        exit 1
    fi

    rs_require_systemd
    UNIT_NNP=$(rs_new_unit rs04y)
    UNIT_ALLOW=$(rs_new_unit rs04n)
    LOG_INFO "unit names: nnp=${UNIT_NNP}.service allow=${UNIT_ALLOW}.service; helper=${ESC_BIN} user=${NOBODY_USER} uid=${NOBODY_UID}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rs_run_unit "${UNIT_ALLOW}" 60 "User=${NOBODY_USER}" "NoNewPrivileges=no" -- "${ESC_BIN}" -u
    allow_rc=$(rs_effective_rc)
    allow_euid=$(head -n 1 "${RS_OUT}" 2>/dev/null | tr -d '[:space:]')

    rs_run_unit "${UNIT_NNP}" 60 "User=${NOBODY_USER}" "NoNewPrivileges=yes" -- "${ESC_BIN}" -u
    nnp_rc=$(rs_effective_rc)
    nnp_euid=$(head -n 1 "${RS_OUT}" 2>/dev/null | tr -d '[:space:]')

    LOG_INFO "对照(NoNewPrivileges=no) euid='${allow_euid}' rc=${allow_rc}; 被测(NoNewPrivileges=yes) euid='${nnp_euid}' rc=${nnp_rc}"

    if [ "${allow_euid}" != "0" ]; then
        LOG_ERROR "对照失败: NoNewPrivileges=no 时 setuid 未提权 (期望 euid=0, 实测 '${allow_euid}' rc=${allow_rc}); ${ESC_DIR} 挂载选项: $(timeout 20 findmnt -no TARGET,OPTIONS -T "${ESC_DIR}" 2>&1 | tr '\n' '|'); 文件属性: $(timeout 10 stat -c '%a %U:%G' "${ESC_BIN}" 2>&1 | tr '\n' '|')"
    fi
    if [ "${nnp_euid}" = "0" ]; then
        LOG_ERROR "NoNewPrivileges 未生效: 单元内 setuid 仍把 euid 提到 0 (期望 euid=${NOBODY_UID}); 单元属性: $(timeout 30 systemctl show -p NoNewPrivileges -p User -p Result --value "${UNIT_NNP}.service" 2>&1 | tr '\n' '|')"
    fi
    if [ -n "${nnp_euid}" ] && [ "${nnp_euid}" != "0" ] && [ "${nnp_euid}" != "${NOBODY_UID}" ]; then
        LOG_WARN "被测单元 euid='${nnp_euid}' 与 nobody uid=${NOBODY_UID} 不一致 (未提权即为通过, 仅记录)"
    fi

    [ "${allow_euid}" = "0" ] && [ "${nnp_rc}" -eq 0 ] && [ -n "${nnp_euid}" ] && [ "${nnp_euid}" != "0" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=NoNewPrivileges=yes 下的 setuid 提权 expected 被拦 (对照 euid=0, 实测被测 euid='${nnp_euid}' rc=${nnp_rc}; nobody uid=${NOBODY_UID})" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rs_unit_cleanup "${UNIT_NNP}"
    rs_unit_cleanup "${UNIT_ALLOW}"
    timeout 10 rm -f "${ESC_BIN}"
    timeout 10 rmdir "${ESC_DIR}" 2>/dev/null
    timeout 10 rm -rf "${ESC_DIR}" "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
