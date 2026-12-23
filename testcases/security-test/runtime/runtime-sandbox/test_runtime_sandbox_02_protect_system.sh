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
# @Desc      :   Security test: ProtectSystem=strict makes /usr read-only while an explicitly allowed path stays writable
# @TC        :   TC-SEC-RS-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/runtime/runtime-sandbox/runtime_sandbox_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_runtime_sandbox_02_protect_system"
MARK="/usr/.sec_runtime_sandbox_02_probe"
RAND_TAG="$$_${RANDOM}"
RW_ROOT="/var/tmp/sec_runtime_sandbox_02_${RAND_TAG}"
RW_DIR="${RW_ROOT}/allowed"
PROBE="${TEST_DIR}/probe.sh"
UNIT=""

# 判据（行为验证）：
#   单元属性 ProtectSystem=strict + ReadWritePaths=<RW_DIR>
#   * 写 /usr 必须失败（EROFS）——这是 strict 的核心效果；
#   * 写 ReadWritePaths 指定的目录必须成功。
# 注意：ProtectSystem=strict 把**整个**文件系统（除 /dev /proc /sys）挂成只读，
# /var 也在其中，所以"写 /var 成功"只能通过 ReadWritePaths 显式放行的那条路径
# 来构造正对照；不放行时 /var/tmp 同样是只读的（本用例不要求它成功）。
# 正对照的意义：证明 /usr 写失败是挂载保护造成的，而不是根文件系统本身出了别的
# 毛病（例如 ENOSPC/EACCES），否则"写 /usr 失败"不可归因。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}" "${RW_DIR}"
    timeout 10 chmod 0755 "${RW_ROOT}" "${RW_DIR}"
    timeout 10 rm -f "${MARK}"
    RS_OUT="${TEST_DIR}/unit.out"

    cat >"${PROBE}" <<'EOF'
#!/bin/sh
# 单元内探针：分别尝试写 /usr 与调用方放行的目录，只打印判定结果（不进 CHECK_RESULT）。
rw_dir=$1
usr=readonly
allowed=readonly
if touch /usr/.sec_runtime_sandbox_02_probe 2>/dev/null; then
    usr=writable
fi
if touch "${rw_dir}/probe" 2>/dev/null; then
    allowed=writable
fi
printf 'usr=%s allowed=%s\n' "${usr}" "${allowed}"
EOF
    timeout 10 chmod 0755 "${PROBE}"

    rs_require_systemd
    UNIT=$(rs_new_unit rs02)
    LOG_INFO "unit name: ${UNIT}.service; allowed path: ${RW_DIR}; probe: ${PROBE}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rs_run_unit "${UNIT}" 60 "ProtectSystem=strict" "ReadWritePaths=${RW_DIR}" -- /bin/sh "${PROBE}" "${RW_DIR}"
    unit_rc=$(rs_effective_rc)
    unit_out=$(tr '\n' '|' <"${RS_OUT}" 2>/dev/null | head -c 400)

    usr_state=$(printf '%s' "${unit_out}" | sed -n 's/.*usr=\([a-z]*\).*/\1/p')
    allowed_state=$(printf '%s' "${unit_out}" | sed -n 's/.*allowed=\([a-z]*\).*/\1/p')
    LOG_INFO "unit=${UNIT}.service rc=${unit_rc} usr=${usr_state:-<unparsed>} allowed=${allowed_state:-<unparsed>} output='${unit_out}'"

    if [ "${usr_state}" != "readonly" ]; then
        LOG_ERROR "ProtectSystem=strict 未拦住 /usr 写入: usr=${usr_state:-<unparsed>} (期望 readonly), 输出='${unit_out}'; 单元属性: $(timeout 30 systemctl show -p ProtectSystem -p ReadWritePaths -p Result --value "${UNIT}.service" 2>&1 | tr '\n' '|')"
    fi
    if [ "${allowed_state}" != "writable" ]; then
        LOG_ERROR "正对照失败: ReadWritePaths=${RW_DIR} 下仍不可写 (allowed=${allowed_state:-<unparsed>}), 无法证明 /usr 只读来自 ProtectSystem; 输出='${unit_out}'; 该路径挂载选项: $(timeout 20 findmnt -no TARGET,OPTIONS -T "${RW_DIR}" 2>&1 | tr '\n' '|')"
    fi
    if [ -e "${MARK}" ]; then
        LOG_ERROR "保护失效证据: /usr 下被创建了 ${MARK} (期望 strict 下不可创建), ls -l: $(timeout 10 ls -l "${MARK}" 2>&1 | tr '\n' '|')"
    fi

    [ "${usr_state}" = "readonly" ] && [ "${allowed_state}" = "writable" ] && [ ! -e "${MARK}" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=ProtectSystem=strict 下的 /usr 写入 expected 失败(readonly) 且 ReadWritePaths 目录写入成功(writable) actual usr=${usr_state:-<unparsed>} allowed=${allowed_state:-<unparsed>} unit_rc=${unit_rc} 输出='${unit_out}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rs_unit_cleanup "${UNIT}"
    # /usr 探针若因保护失效被创建，必须删掉，避免污染后续用例。
    timeout 10 rm -f "${MARK}"
    timeout 10 rm -rf "${TEST_DIR}" "${RW_ROOT}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
