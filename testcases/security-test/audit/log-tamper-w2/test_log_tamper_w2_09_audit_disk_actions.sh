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
# @Desc      :   Security test: auditd does not silently ignore disk-full/disk-error/low-space events (no 'ignore' action)
# @TC        :   TC-SEC-LTW2-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_log_tamper_w2_09_audit_disk"
CONF=/etc/audit/auditd.conf

function auditd_get() {
    awk -F= -v k="$1" '
        /^[[:space:]]*#/ { next }
        {
            key = $1
            gsub(/[[:space:]]/, "", key)
            if (key == k) {
                v = $2
                sub(/[[:space:]]*#.*$/, "", v)
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
                value = v
            }
        }
        END { print value }
    ' "${CONF}" 2>/dev/null
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    ltw2_note_audit_disabled
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if [ ! -r "${CONF}" ]; then
        LOG_ERROR "前置缺失: ${CONF} 不存在或不可读"
        exit 1
    fi
    full=$(auditd_get disk_full_action)
    error=$(auditd_get disk_error_action)
    space=$(auditd_get space_left_action)
    LOG_INFO "disk_full_action='${full:-<unset>}' disk_error_action='${error:-<unset>}' space_left_action='${space:-<unset>}'"

    bad=""
    for pair in "disk_full_action:${full}" "disk_error_action:${error}" "space_left_action:${space}"; do
        key=${pair%%:*}
        value=${pair#*:}
        case "${value}" in
            '' | ignore) bad="${bad}${key}=${value:-<unset>} " ;;
        esac
    done
    LOG_INFO "忽略型/未设置项: ${bad:-<none>}"

    result=1
    [ -z "${bad}" ] && result=0
    printf 'object=audit-disk-actions expected=none-ignore actual_full=%s actual_error=%s actual_space=%s\n' \
        "${full:-unset}" "${error:-unset}" "${space:-unset}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 auditd 的 disk_full_action/disk_error_action/space_left_action 均已设置且不为 ignore, 实测不合规: '${bad:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
