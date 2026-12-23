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
# @Desc      :   Security test: no telnet/ftp/rsh/rlogin/rexec binary is package-provided and none is listening
# @TC        :   TC-SEC-NF-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_network_firewall_03_no_legacy_cleartext"
LEGACY_CMDS="telnet ftp rsh rlogin rexec"
LEGACY_PORTS="21 23 512 513 514"

# 判据（两个面都必须是 0）：
#   1) 二进制面：上面 5 个命令在 /usr/bin、/usr/sbin 下存在时，必须没有任何包提供它
#      （rpm -q --whatprovides <path>，不用包名查询，避免 Provides 假阴性）；
#   2) 端口面：ss -lntupH 的监听端口里不得出现 21/23/512/513/514（明文协议端口）。
# 只查 rpm -q 包名会漏掉"被别的包顺带装进来"的二进制，只查端口会漏掉"装了但没跑"。
function provided_legacy() {
    local out=$1 cmd path
    : >"${out}"
    for cmd in ${LEGACY_CMDS}; do
        for path in "/usr/bin/${cmd}" "/usr/sbin/${cmd}"; do
            [ -e "${path}" ] || continue
            provider=$(timeout 30 rpm -q --whatprovides "${path}" 2>/dev/null)
            if [ $? -eq 0 ] && [ -n "${provider}" ]; then
                printf '%s -> %s\n' "${path}" "${provider}" >>"${out}"
            fi
        done
    done
}

function legacy_listeners() {
    local src=$1 out=$2
    : >"${out}"
    timeout 20 awk -v ports="${LEGACY_PORTS}" '
        BEGIN { n = split(ports, p, " "); for (i = 1; i <= n; i++) bad[p[i]] = 1 }
        {
            c = split($5, parts, ":")
            port = parts[c]
            gsub(/[^0-9]/, "", port)
            if (port in bad) { print $1, port }
        }
    ' "${src}" >>"${out}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 查询包与监听 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if ! command -v ss >/dev/null 2>&1; then
        ( DNF_INSTALL "iproute" )
        install_rc=$?
        if ! command -v ss >/dev/null 2>&1; then
            LOG_ERROR "前置校验失败: ss 缺失且装 iproute 后仍不可用 (DNF_INSTALL rc=${install_rc}; dnf list --available iproute 原文: $(timeout 90 dnf list --available iproute 2>&1 | timeout 10 head -n 5 | timeout 10 tr '\n' ' '))"
            exit 1
        fi
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    provided_legacy "${TEST_DIR}/binaries.list"
    binary_count=$(timeout 10 wc -l <"${TEST_DIR}/binaries.list")
    timeout 30 ss -lntupH >"${TEST_DIR}/ss.out" 2>"${TEST_DIR}/ss.err"
    ss_rc=$?
    if [ "${ss_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: ss -lntupH 失败 (期望 rc=0, 实测 rc=${ss_rc}) stderr='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/ss.err")'"
        exit 1
    fi
    legacy_listeners "${TEST_DIR}/ss.out" "${TEST_DIR}/ports.list"
    LC_ALL=C timeout 20 sort -u "${TEST_DIR}/ports.list" -o "${TEST_DIR}/ports.list"
    listener_count=$(timeout 10 wc -l <"${TEST_DIR}/ports.list")
    # 正对照：必须有监听面可判，否则端口面 0 命中可能只是 ss 没输出。
    total_listeners=$(timeout 10 wc -l <"${TEST_DIR}/ss.out")

    LOG_INFO "包提供的明文协议二进制 ${binary_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/binaries.list")"
    LOG_INFO "明文协议监听 ${listener_count} 项: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/ports.list") (监听总数 ${total_listeners})"

    verdict=0
    [ "${binary_count}" -eq 0 ] || verdict=1
    [ "${listener_count}" -eq 0 ] || verdict=1
    [ "${total_listeners}" -ge 1 ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=telnet/ftp/rsh/rlogin/rexec expected 0 个包提供二进制 且 0 个明文端口(21/23/512/513/514)监听 actual 二进制 ${binary_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/binaries.list") 端口 ${listener_count} 项: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/ports.list") 监听总数 ${total_listeners}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
