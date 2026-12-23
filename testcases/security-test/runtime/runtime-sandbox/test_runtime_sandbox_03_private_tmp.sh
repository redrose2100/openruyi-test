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
# @Desc      :   Security test: PrivateTmp=yes gives the unit a /tmp with a different inode than the host /tmp
# @TC        :   TC-SEC-RS-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/runtime/runtime-sandbox/runtime_sandbox_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_runtime_sandbox_03_private_tmp"
UNIT_PRIVATE=""
UNIT_PLAIN=""

# 判据（inode 对比，不 grep unit 文件）：
#   host  = `stat -c %i /tmp`；
#   plain = 不设 PrivateTmp 的单元里 `stat -c %i /tmp` 必须与 host 相同；
#   priv  = PrivateTmp=yes 的单元里 `stat -c %i /tmp` 必须与 host 不同。
# priv 与 host 相同 = 私有 /tmp 没生效（判红）；plain 与 host 不同说明单元本身
# 就活在别的挂载命名空间里，priv 的差异不能归因于 PrivateTmp（同样判红并打印证据）。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    RS_OUT="${TEST_DIR}/unit.out"

    rs_require_systemd
    UNIT_PRIVATE=$(rs_new_unit rs03p)
    UNIT_PLAIN=$(rs_new_unit rs03n)
    LOG_INFO "unit names: private=${UNIT_PRIVATE}.service plain=${UNIT_PLAIN}.service"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    host_inode=$(timeout 10 stat -c '%i' /tmp 2>"${TEST_DIR}/stat.err")
    LOG_INFO "host /tmp inode=${host_inode}"

    rs_run_unit "${UNIT_PLAIN}" 60 -- /bin/sh -c 'stat -c %i /tmp'
    plain_rc=$(rs_effective_rc)
    plain_inode=$(head -n 1 "${RS_OUT}" 2>/dev/null | tr -d '[:space:]')

    rs_run_unit "${UNIT_PRIVATE}" 60 "PrivateTmp=yes" -- /bin/sh -c 'stat -c %i /tmp'
    priv_rc=$(rs_effective_rc)
    priv_inode=$(head -n 1 "${RS_OUT}" 2>/dev/null | tr -d '[:space:]')

    LOG_INFO "plain unit rc=${plain_rc} /tmp inode='${plain_inode}'; private unit rc=${priv_rc} /tmp inode='${priv_inode}'"
    LOG_INFO "host /tmp mount: $(timeout 20 findmnt -no TARGET,FSTYPE,OPTIONS -T /tmp 2>&1 | tr '\n' '|')"

    if [ -z "${priv_inode}" ] || [ "${priv_rc}" -ne 0 ]; then
        LOG_ERROR "私有单元取值失败: rc=${priv_rc} inode='${priv_inode}' (期望 rc=0 且输出整数); 单元属性: $(timeout 30 systemctl show -p PrivateTmp -p Result --value "${UNIT_PRIVATE}.service" 2>&1 | tr '\n' '|')"
    fi
    if [ "${priv_inode}" = "${host_inode}" ]; then
        LOG_ERROR "PrivateTmp=yes 未生效: 单元内 /tmp inode=${priv_inode} 与宿主 /tmp inode=${host_inode} 相同 (期望不同); 单元属性 PrivateTmp=$(timeout 30 systemctl show -p PrivateTmp --value "${UNIT_PRIVATE}.service" 2>&1 | tr '\n' '|')"
    fi
    if [ "${plain_inode}" != "${host_inode}" ]; then
        LOG_ERROR "对照异常: 未设 PrivateTmp 的单元内 /tmp inode='${plain_inode}' 与宿主 '${host_inode}' 不同 (期望相同), 私有单元的差异无法归因于 PrivateTmp"
    fi

    [ -n "${priv_inode}" ] && [ "${priv_rc}" -eq 0 ] && [ "${priv_inode}" != "${host_inode}" ] && [ "${plain_inode}" = "${host_inode}" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=PrivateTmp=yes 下的 /tmp inode expected 与宿主不同 (宿主=${host_inode}, 对照单元=${plain_inode}) actual 私有单元=${priv_inode} (rc=${priv_rc})" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rs_unit_cleanup "${UNIT_PRIVATE}"
    rs_unit_cleanup "${UNIT_PLAIN}"
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
