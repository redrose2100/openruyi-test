#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: when rsyslog forwards logs off-box every forwarding action is TLS-wrapped; no forwarding is recorded, not failed
# @TC        :   TC-SEC-LT-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=90

TEST_DIR="/tmp/sec_log_tamper_04_rsyslog_tls_forward"
CONF_FILES="/etc/rsyslog.conf"
CONF_DIR="/etc/rsyslog.d"

# 判据（只看生效配置源：rsyslog.conf + rsyslog.d/*.conf，去掉注释行）：
#   * 没有任何外发动作（`@host` / `@@host` / `action(type="omfwd" ...)`）：
#     记为"未启用外发"，不算红，但把扫描到的文件与结论打印出来；
#   * 有外发动作：每个动作都必须带 TLS 驱动
#     （StreamDriver="gtls"/"ossl" 且 StreamDriverMode="1"），否则明文外发判红；
#   * 明文 UDP `@host` 与裸 TCP `@@host` 一律视为未加密。
#
# 另外给出端口证据：TLS 外发惯例走 6514，明文走 514。端口仅作证据，不作判据
# （运维可能改端口，判据是驱动与模式）。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    installed=1
    if ! timeout 30 rpm -q --whatprovides rsyslog >/dev/null 2>&1; then
        # rsyslog 不在机器上 = 没有 syslog 外发通道，属"未启用外发"，不是失败条件。
        installed=0
        LOG_INFO "rsyslog 未安装 (rpm -q --whatprovides rsyslog rc!=0), 没有可外发的 syslog 通道, 按未启用外发记录"
        forward_count=0
        insecure_count=0
        : >"${TEST_DIR}/insecure.lines"
    fi

    if [ "${installed}" -eq 1 ]; then
        : >"${TEST_DIR}/conf.list"
        [ -f "${CONF_FILES}" ] && printf '%s\n' "${CONF_FILES}" >>"${TEST_DIR}/conf.list"
        for f in "${CONF_DIR}"/*.conf; do
            [ -f "${f}" ] && printf '%s\n' "${f}" >>"${TEST_DIR}/conf.list"
        done
        conf_count=$(grep -c . "${TEST_DIR}/conf.list")
        LOG_INFO "扫描 rsyslog 生效配置源 ${conf_count} 个: $(tr '\n' ' ' <"${TEST_DIR}/conf.list")"
        if [ "${conf_count}" -eq 0 ]; then
            LOG_ERROR "前置缺失: rsyslog 已安装但既没有 /etc/rsyslog.conf 也没有 /etc/rsyslog.d/*.conf (期望至少一份配置, 实测 0 份); rpm -ql rsyslog: $(timeout 30 rpm -ql rsyslog 2>&1 | grep -E 'rsyslog(\.conf|\.d)' | tr '\n' ' ' | head -c 300)"
            exit 1
        fi

        : >"${TEST_DIR}/forward.lines"
        : >"${TEST_DIR}/insecure.lines"
        while IFS= read -r f; do
            # 去掉注释行与行尾注释，再找外发动作。
            timeout 30 sed -e 's/#.*$//' "${f}" |
                grep -nE '(@@?[A-Za-z0-9_.]|action[[:space:]]*\(.*omfwd|\bomfwd\b)' |
                sed -e "s|^|${f}:|" >>"${TEST_DIR}/forward.lines"
        done <"${TEST_DIR}/conf.list"

        while IFS= read -r line; do
            [ -n "${line}" ] || continue
            # TLS 证据：RainerScript 驱动 + 模式，或老式模板里的 gtls/ossl 驱动。
            if printf '%s\n' "${line}" | grep -qiE 'StreamDriver[[:space:]]*=[[:space:]]*"?(gtls|ossl)"?' &&
                printf '%s\n' "${line}" | grep -qE 'StreamDriverMode[[:space:]]*=[[:space:]]*"?1"?' ; then
                continue
            fi
            printf '%s\n' "${line}" >>"${TEST_DIR}/insecure.lines"
        done <"${TEST_DIR}/forward.lines"

        forward_count=$(grep -c . "${TEST_DIR}/forward.lines")
        insecure_count=$(grep -c . "${TEST_DIR}/insecure.lines")
    fi
    LOG_INFO "外发动作 ${forward_count} 条, 未用 TLS ${insecure_count} 条"$'\n'"$(head -n 10 "${TEST_DIR}/forward.lines")"
    LOG_INFO "端口证据: ss -lntup 中 514/6514: $(timeout 20 ss -lntup 2>/dev/null | grep -E ':(514|6514)\b' | tr '\n' '|' | head -c 300)"

    verdict=1
    if [ "${insecure_count}" -ne 0 ]; then
        verdict=0
        LOG_ERROR "rsyslog 存在明文外发动作 ${insecure_count} 条 (期望外发动作都带 StreamDriver=gtls/ossl 且 StreamDriverMode=\"1\"): $(head -n 5 "${TEST_DIR}/insecure.lines" | tr '\n' '|' | head -c 600)"
    elif [ "${forward_count}" -eq 0 ]; then
        LOG_INFO "rsyslog 无外发动作, 按未启用外发记录 (不算红): $(head -n 20 "${TEST_DIR}/conf.list" | tr '\n' ' ')"
    fi

    printf 'forward=%s insecure=%s verdict=%s\n' "${forward_count}" "${insecure_count}" "${verdict}" >"${TEST_DIR}/verdict.txt"
    timeout 10 cat "${TEST_DIR}/verdict.txt"
    [ "${verdict}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=rsyslog 外发通道 expected 有外发动作时每条都使用 TLS (gtls/ossl + StreamDriverMode=1), 无外发记未启用 actual 外发动作 ${forward_count} 条, 明文 ${insecure_count} 条: $(head -n 3 "${TEST_DIR}/insecure.lines" | tr '\n' '|' | head -c 500)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
