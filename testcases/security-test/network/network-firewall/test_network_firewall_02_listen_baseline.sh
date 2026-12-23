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
# @Desc      :   Security test: the listening socket set adds no port outside the committed baseline
# @TC        :   TC-SEC-NF-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_network_firewall_02_listen_baseline"
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BASELINE_FILE="${SCRIPT_DIR}/baseline/listen.txt"

# 归一化口径（采数与运行必须一致）：
#   `ss -lntupH` -> 每行 "proto port"；port 取 Local Address:Port 的最后一段数字
#   （`*:22`、`0.0.0.0:22`、`[::]:22`、`127.0.0.53:53` 都归一成端口号），
#   去重后 LC_ALL=C 排序。只比协议+端口，不比绑定地址：地址变化（是否有 IPv6、
#   resolved 的 stub 地址是 .53 还是 .54）在镜像间不稳定，比进去会产生假红。
# 断言指向：实际 ⊆ 基线（新增端口才红；少监听只记录）。
function listen_ports() {
    local src=$1 out=$2
    timeout 20 awk '
        {
            proto = $1
            n = split($5, parts, ":")
            port = parts[n]
            gsub(/[^0-9]/, "", port)
            if (proto != "" && port != "") { print proto, port }
        }
    ' "${src}" | LC_ALL=C sort -u >"${out}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 看进程信息 (-p) (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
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
    if [ ! -f "${BASELINE_FILE}" ]; then
        LOG_ERROR "前置校验失败: 缺少监听面基线 ${BASELINE_FILE} (期望随用例入库, 实测不存在; 基线缺失时不放行, fail-closed)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 20 grep -vE '^[[:space:]]*(#|$)' "${BASELINE_FILE}" >"${TEST_DIR}/baseline.raw"
    declared=$(timeout 10 grep -oE 'entries=[0-9]+' "${BASELINE_FILE}" | timeout 10 tail -n 1 | timeout 10 sed 's/entries=//')
    baseline_count=$(timeout 10 wc -l <"${TEST_DIR}/baseline.raw")
    if [ -z "${declared}" ]; then
        LOG_ERROR "前置校验失败: 基线 ${BASELINE_FILE} 缺少 entries= 采数元信息 (期望首行含 entries=N, 实测首行: $(timeout 10 head -n 1 "${BASELINE_FILE}"))"
        exit 1
    fi
    if [ "${declared}" -ne "${baseline_count}" ]; then
        LOG_ERROR "前置校验失败: 基线条目数与 entries= 不一致 (期望 ${declared}, 实测 ${baseline_count}), 基线被截断时断言会漏掉真实新增, fail-closed"
        exit 1
    fi

    timeout 30 ss -lntupH >"${TEST_DIR}/ss.out" 2>"${TEST_DIR}/ss.err"
    ss_rc=$?
    if [ "${ss_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: ss -lntupH 失败 (期望 rc=0, 实测 rc=${ss_rc}) stderr='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/ss.err")'"
        exit 1
    fi
    listen_ports "${TEST_DIR}/ss.out" "${TEST_DIR}/actual.list"
    # 基线文件本身就是 "proto port" 形式（采数输出），只做排序去重，不再走 ss 解析。
    LC_ALL=C timeout 20 sort -u "${TEST_DIR}/baseline.raw" -o "${TEST_DIR}/baseline.list"

    LC_ALL=C timeout 20 comm -23 "${TEST_DIR}/actual.list" "${TEST_DIR}/baseline.list" >"${TEST_DIR}/new.list"
    LC_ALL=C timeout 20 comm -13 "${TEST_DIR}/actual.list" "${TEST_DIR}/baseline.list" >"${TEST_DIR}/reduced.list"
    new_count=$(timeout 10 wc -l <"${TEST_DIR}/new.list")
    reduced_count=$(timeout 10 wc -l <"${TEST_DIR}/reduced.list")
    LOG_INFO "实际监听 $(timeout 10 wc -l <"${TEST_DIR}/actual.list") 项: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/actual.list")"
    LOG_INFO "基线 ${baseline_count} 项, 基线外新增 ${new_count} 项: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/new.list")"
    if [ "${reduced_count}" -gt 0 ]; then
        LOG_INFO "基线内实际未监听 ${reduced_count} 项(只记录, 不判红): $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/reduced.list")"
    fi

    # 正对照：实际集合必须非空，否则 ss 输出口径塌缩时"0 个新增"没有意义。
    actual_count=$(timeout 10 wc -l <"${TEST_DIR}/actual.list")
    verdict=0
    [ "${new_count}" -eq 0 ] || verdict=1
    [ "${actual_count}" -ge 1 ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=ss -lntup 监听端口集 expected 相对基线 ${BASELINE_FILE} 新增 0 项 actual 新增 ${new_count} 项: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/new.list"); 实际 ${actual_count} 项: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/actual.list")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

# 采数入口（只打印、不断言），用于刷新 baseline/listen.txt：
#   bash test_network_firewall_02_listen_baseline.sh --collect
function collect_baseline() {
    if ! command -v ss >/dev/null 2>&1; then
        printf 'ss 不可用, 无法采数 (期望 iproute 提供)\n' >&2
        return 1
    fi
    local tmp image value
    tmp=$(mktemp -d)
    ss -lntupH >"${tmp}/ss.out" 2>/dev/null
    listen_ports "${tmp}/ss.out" "${tmp}/actual.list"
    image=$(. /etc/os-release 2>/dev/null && printf '%s' "${PRETTY_NAME:-unknown}")
    printf '# image="%s" date=%s command="ss -lntupH" entries=%s\n' \
        "${image}" "$(date -Iseconds)" "$(wc -l <"${tmp}/actual.list")"
    cat "${tmp}/actual.list"
    rm -rf "${tmp}"
}

# 离线自证：用 fixture 的 ss 输出证明"基线外端口必须判红、少监听不判红"。
# mugen 以 `bash <本文件>` 无参数调用，不会进入这个分支。
function listen_selftest() {
    local tmp failures=0
    tmp=$(mktemp -d)
    printf '%s\n' 'tcp 22' 'tcp 5355' 'udp 68' >"${tmp}/baseline.raw"
    LC_ALL=C sort -u "${tmp}/baseline.raw" -o "${tmp}/baseline.list"

    # 1) 实际与基线一致 -> 必须绿
    printf '%s\n' 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:*' 'tcp LISTEN 0 4096 [::]:22 [::]:*' 'udp UNCONN 0 0 0.0.0.0:68 0.0.0.0:*' 'tcp LISTEN 0 4096 *:5355 *:*' >"${tmp}/ss.same"
    listen_ports "${tmp}/ss.same" "${tmp}/actual1.list"
    LC_ALL=C comm -23 "${tmp}/actual1.list" "${tmp}/baseline.list" >"${tmp}/new1.list"
    [ ! -s "${tmp}/new1.list" ] && printf 'PASS 用例1(一致应绿): 实际=%s\n' "$(tr '\n' ' ' <"${tmp}/actual1.list")" || {
        printf 'FAIL 用例1(一致应绿): %s\n' "$(tr '\n' ' ' <"${tmp}/new1.list")"
        failures=$((failures + 1))
    }

    # 2) 多一个基线外端口 4444/tcp -> 必须判红
    printf '%s\n' 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:*' 'tcp LISTEN 0 128 0.0.0.0:4444 0.0.0.0:*' >"${tmp}/ss.new"
    listen_ports "${tmp}/ss.new" "${tmp}/actual2.list"
    LC_ALL=C comm -23 "${tmp}/actual2.list" "${tmp}/baseline.list" >"${tmp}/new2.list"
    grep -qx 'tcp 4444' "${tmp}/new2.list" && printf 'PASS 用例2(新增端口应红): %s\n' "$(tr '\n' ' ' <"${tmp}/new2.list")" || {
        printf 'FAIL 用例2(新增端口应红): %s\n' "$(tr '\n' ' ' <"${tmp}/new2.list")"
        failures=$((failures + 1))
    }

    # 3) 少监听（没有 68/udp）-> 必须绿，只进 reduced
    printf '%s\n' 'tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:*' >"${tmp}/ss.fewer"
    listen_ports "${tmp}/ss.fewer" "${tmp}/actual3.list"
    LC_ALL=C comm -23 "${tmp}/actual3.list" "${tmp}/baseline.list" >"${tmp}/new3.list"
    LC_ALL=C comm -13 "${tmp}/actual3.list" "${tmp}/baseline.list" >"${tmp}/reduced3.list"
    { [ ! -s "${tmp}/new3.list" ] && [ -s "${tmp}/reduced3.list" ]; } && printf 'PASS 用例3(少监听应绿): reduced=%s\n' "$(tr '\n' ' ' <"${tmp}/reduced3.list")" || {
        printf 'FAIL 用例3(少监听应绿): new=(%s) reduced=(%s)\n' "$(tr '\n' ' ' <"${tmp}/new3.list")" "$(tr '\n' ' ' <"${tmp}/reduced3.list")"
        failures=$((failures + 1))
    }

    rm -rf "${tmp}"
    if [ "${failures}" -ne 0 ]; then
        printf '自测失败: %s 项与预期不符\n' "${failures}"
        return 1
    fi
    printf '自测通过: 3/3\n'
    return 0
}

case "${1:-}" in
    --collect)
        collect_baseline
        exit $?
        ;;
    --fixture-selftest)
        listen_selftest
        exit $?
        ;;
esac

main "$@"
