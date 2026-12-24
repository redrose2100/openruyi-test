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
# @Desc      :   Security test: at least one TLS-protected off-box log shipping path is configured (journal-upload/rsyslog gtls/syslog-ng tls)
# @TC        :   TC-SEC-LTW2-20
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_log_tamper_w2_20_remote"
EVIDENCE="${TEST_DIR}/evidence.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    : >"${EVIDENCE}"
    found=""

    # 1) systemd-journal-upload：unit 已启用且 UploadURL 必须是 https。
    upload_state=$(timeout 20 systemctl is-enabled systemd-journal-upload 2>/dev/null | head -n 1 | tr -d '[:space:]')
    upload_url=""
    if [ -r /etc/systemd/journal-upload.conf ]; then
        upload_url=$(awk -F= '/^[[:space:]]*URL[[:space:]]*=/ {gsub(/[[:space:]]/, "", $2); print $2}' /etc/systemd/journal-upload.conf | tail -n 1)
    fi
    printf 'journal-upload enabled=%s url=%s\n' "${upload_state:-<none>}" "${upload_url:-<none>}" >>"${EVIDENCE}"
    if [ "${upload_state}" = "enabled" ] && [ -n "${upload_url}" ]; then
        case "${upload_url}" in
            https://*) found="${found}journal-upload(https) " ;;
        esac
    fi

    # 2) rsyslog：外发动作必须带 TLS 驱动 + 模式 1。
    rsyslog_tls=0
    if timeout 30 rpm -q --whatprovides rsyslog >/dev/null 2>&1; then
        for f in /etc/rsyslog.conf /etc/rsyslog.d/*.conf; do
            [ -f "${f}" ] || continue
            if timeout 10 grep -qiE 'StreamDriver[[:space:]]*=[[:space:]]*"?(gtls|ossl)"?' "${f}" &&
                timeout 10 grep -qE 'StreamDriverMode[[:space:]]*=[[:space:]]*"?1"?' "${f}"; then
                rsyslog_tls=1
                printf 'rsyslog tls in %s\n' "${f}" >>"${EVIDENCE}"
            fi
        done
    fi
    [ "${rsyslog_tls}" -eq 1 ] && found="${found}rsyslog(gtls) "

    # 3) syslog-ng：配置里出现 tls( 且带 ca-file/证书选项。
    syslogng_tls=0
    if [ -d /etc/syslog-ng ]; then
        if timeout 10 grep -rqE 'tls\(.*(ca-file|key-file|cert-file)' /etc/syslog-ng 2>/dev/null; then
            syslogng_tls=1
            printf 'syslog-ng tls configured\n' >>"${EVIDENCE}"
        fi
    fi
    [ "${syslogng_tls}" -eq 1 ] && found="${found}syslog-ng(tls) "

    LOG_INFO "TLS 外发证据: ${found:-<none>}; 明细: $(tr '\n' '|' <"${EVIDENCE}" | head -c 500)"

    result=1
    [ -n "${found}" ] && result=0
    printf 'object=offbox-log-shipping expected=tls-path-exists actual=%s\n' \
        "${found:-none}" >"${TEST_DIR}/verdict.log"
    CHECK_RESULT "${result}" 0 0 "期望至少存在一条 TLS 保护的外发日志通道 (journal-upload https / rsyslog gtls / syslog-ng tls), 实测 '${found:-<none>}'; 证据: $(tr '\n' '|' <"${EVIDENCE}" | head -c 500)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
