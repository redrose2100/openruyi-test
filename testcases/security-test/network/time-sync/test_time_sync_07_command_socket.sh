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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   Security test: chronyd's command socket is bound to loopback only (bindcmdaddress), so remote users cannot steer the clock
# @TC        :   TC-SEC-TSW2-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_time_sync_07_cmdsock"
CONF=/etc/chrony.conf

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if ! tsw2_have_chrony; then
        install_rc=0
        (DNF_INSTALL "chrony") || install_rc=$?
        LOG_INFO "DNF_INSTALL chrony rc=${install_rc}"
    fi
    if [ ! -f "${CONF}" ]; then
        LOG_ERROR "前置缺失: ${CONF} 不存在; dnf list --available chrony 原文: $(timeout 120 dnf list --available chrony 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cmdport=$(awk '/^[[:space:]]*cmdport[[:space:]]/ {print $2; exit}' "${CONF}" 2>/dev/null)
    addresses=$(awk '/^[[:space:]]*bindcmdaddress[[:space:]]/ {print $2}' "${CONF}" 2>/dev/null | tr '\n' ' ')
    LOG_INFO "cmdport='${cmdport:-<default>}' bindcmdaddress='${addresses:-<default loopback>}'"

    # cmdport 0 = 完全关闭命令端口，等价于安全。
    if [ "${cmdport}" = "0" ]; then
        result=0
        bad="<cmdport-disabled>"
    else
        bad=""
        for addr in ${addresses}; do
            case "${addr}" in
                127.* | ::1 | localhost) ;;
                *) bad="${bad}${addr} " ;;
            esac
        done
        result=1
        [ -z "${bad}" ] && result=0
    fi
    LOG_INFO "非回环 bindcmdaddress: ${bad:-<none>}"

    printf 'object=chrony-command-socket expected=loopback-or-disabled actual_cmdport=%s actual_bind=%s bad=%s\n' \
        "${cmdport:-default}" "${addresses:-default-loopback}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 chronyd 命令端口只绑回环或关闭 (cmdport=0), 实测 cmdport='${cmdport:-<default>}' bindcmdaddress='${addresses:-<default>}' 非回环: '${bad:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
