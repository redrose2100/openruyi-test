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
# @Desc      :   Security test: chrony's drift file and its directory are root-owned and not writable by unprivileged users
# @TC        :   TC-SEC-TSW2-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_time_sync_08_drift"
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

    drift=$(awk '/^[[:space:]]*driftfile[[:space:]]/ {print $2; exit}' "${CONF}" 2>/dev/null)
    [ -n "${drift}" ] || drift=/var/lib/chrony/drift
    dir=$(dirname "${drift}")
    dir_meta=$(timeout 10 stat -c '%U %a' "${dir}" 2>/dev/null)
    dir_owner=$(printf '%s' "${dir_meta}" | awk '{print $1}')
    dir_mode=$(printf '%s' "${dir_meta}" | awk '{print $2}')
    file_verdict="absent"
    if [ -f "${drift}" ]; then
        meta=$(timeout 10 stat -c '%U %a' "${drift}" 2>/dev/null)
        file_owner=$(printf '%s' "${meta}" | awk '{print $1}')
        file_mode=$(printf '%s' "${meta}" | awk '{print $2}')
        file_verdict="${file_owner:-?}:${file_mode:-?}"
    fi
    LOG_INFO "drift='${drift}' dir='${dir}' ${dir_owner:-?}:${dir_mode:-?}; file=${file_verdict}"

    result=1
    if [ "${dir_owner}" = "root" ] && [ $((0${dir_mode} & 022)) -eq 0 ]; then
        case "${file_verdict}" in
            absent) result=0 ;;
            root:*)
                file_mode=${file_verdict#*:}
                [ $((0${file_mode} & 022)) -eq 0 ] && result=0
                ;;
        esac
    fi
    printf 'object=chrony-drift expected=root-owned,no-gw-ow actual_dir=%s:%s actual_file=%s\n' \
        "${dir_owner:-?}" "${dir_mode:-?}" "${file_verdict}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 drift 目录 ${dir} 属主 root 且组/其他不可写, drift 文件存在时同样不可写, 实测目录 ${dir_owner:-?}:${dir_mode:-?} 文件 ${file_verdict}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
