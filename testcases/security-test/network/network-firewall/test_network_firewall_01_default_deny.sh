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
# @Desc      :   Security test: a default-deny inbound policy exists (nft policy / iptables -P / firewalld target)
# @TC        :   TC-SEC-NF-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_network_firewall_01_default_deny"

# 判据：三种生效面任一成立即可（不读配置文件文本）：
#   * nft:      `nft list ruleset` 里 chain 的 `policy drop` / `policy reject`
#   * iptables: `iptables -S` 里 INPUT 链的 `-P INPUT DROP` / `REJECT`
#   * firewalld: 运行中且默认 zone 的 target 为 DROP/REJECT/default
# 什么都没装时先试装 nftables，仍装不上则判红，并把 dnf 原文带进失败消息
# （区分"我们没装"与"发行版没有"）。
function nft_default_deny() {
    local out=$1
    timeout 30 nft list ruleset >"${out}" 2>&1 || return 1
    timeout 20 awk '/policy[ \t]+(drop|reject)/ { found = 1 } END { exit !found }' "${out}"
}

function iptables_default_deny() {
    local out=$1
    timeout 30 iptables -S >"${out}" 2>&1 || return 1
    timeout 20 awk '$1 == "-P" && $2 == "INPUT" && ($3 == "DROP" || $3 == "REJECT") { found = 1 } END { exit !found }' "${out}"
}

function firewalld_default_deny() {
    local out=$1 zone target
    timeout 20 systemctl is-active firewalld >/dev/null 2>&1 || return 1
    zone=$(timeout 20 firewall-cmd --get-default-zone 2>/dev/null)
    [ -n "${zone}" ] || return 1
    timeout 20 firewall-cmd --info-zone="${zone}" >"${out}" 2>&1 || return 1
    target=$(timeout 10 awk -F': *' '$1 ~ /target/ { print $2; exit }' "${out}")
    printf 'zone=%s target=%s\n' "${zone}" "${target}" >"${out}.summary"
    case "${target}" in
        DROP | REJECT | default) return 0 ;;
        *) return 1 ;;
    esac
}

function any_default_deny() {
    nft_default_deny "${TEST_DIR}/nft.out" && { printf 'nft\n'; return 0; }
    iptables_default_deny "${TEST_DIR}/iptables.out" && { printf 'iptables\n'; return 0; }
    firewalld_default_deny "${TEST_DIR}/firewalld.out" && { printf 'firewalld\n'; return 0; }
    return 1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读取防火墙状态 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    source_kind=$(any_default_deny)
    if [ -z "${source_kind}" ]; then
        # 一个防火墙工具都没有时先装 nftables 再判；装上也只会得到空 ruleset（那就是缺口本身）。
        if ! command -v nft >/dev/null 2>&1 && ! command -v iptables >/dev/null 2>&1 &&
            ! command -v firewall-cmd >/dev/null 2>&1; then
            ( DNF_INSTALL "nftables" )
            install_rc=$?
            LOG_WARN "三种防火墙工具都不存在, DNF_INSTALL nftables rc=${install_rc}, 重新判定"
            source_kind=$(any_default_deny)
        fi
    fi
    LOG_INFO "默认拒绝来源='${source_kind:-<无>}'"
    LOG_INFO "nft 输出前 20 行: $(timeout 10 head -n 20 <"${TEST_DIR}/nft.out" 2>/dev/null | timeout 10 tr '\n' '|' | timeout 10 head -c 500)"
    LOG_INFO "iptables -S 输出前 20 行: $(timeout 10 head -n 20 <"${TEST_DIR}/iptables.out" 2>/dev/null | timeout 10 tr '\n' '|' | timeout 10 head -c 500)"
    LOG_INFO "firewalld: $(timeout 10 cat "${TEST_DIR}/firewalld.out.summary" 2>/dev/null || printf '<未运行或不可用>')"

    verification=""
    if [ -z "${source_kind}" ]; then
        verification="; dnf list --available nftables 原文: $(timeout 90 dnf list --available nftables 2>&1 | timeout 10 head -n 5 | timeout 10 tr '\n' ' ')"
    fi

    test -n "${source_kind}"
    CHECK_RESULT $? 0 0 "object=入站默认拒绝策略 expected nft policy drop/reject 或 iptables -P INPUT DROP/REJECT 或 firewalld 默认 zone target=DROP/REJECT actual 未找到 (nft='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/nft.out" 2>/dev/null | timeout 10 head -c 300)' iptables='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/iptables.out" 2>/dev/null | timeout 10 head -c 300)')${verification}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
