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
# @Desc      :   crypto-policy 域私有 helper：policy 取值、openssl 生效协议下限、
#                协议版本排序。文件名以 _lib.sh 结尾，不是用例；本文件不放
#                CHECK_RESULT（判定只写在用例里，一例一条）。
#                口径说明：本域的判据一律取"生效集合"（`openssl ciphers -v` 的
#                实际输出、`update-crypto-policies --show` 的实际返回值），不 grep
#                配置文件文本；`openssl.cnf` 只在"配置是否真的生效"这一条里与
#                生效值对照。
# #############################################

CP_CMD_T=120

# 前置：openssl 必须可用；缺失先装，装完仍缺才判红。
function cp_require_openssl() {
    if ! command -v openssl >/dev/null 2>&1; then
        local install_rc=0
        (DNF_INSTALL "openssl") || install_rc=$?
        LOG_INFO "DNF_INSTALL openssl rc=${install_rc}"
    fi
    if ! command -v openssl >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: openssl 不可用 (期望 command -v openssl 成功, 实测为空); dnf list --available openssl 原文: $(timeout 60 dnf list --available openssl 2>&1 | tr '\n' ' ' | head -c 600)"
        exit 1
    fi
    LOG_INFO "openssl 版本: $(timeout 10 openssl version 2>&1)"
}

# 协议版本 → 排序值（数值越大越严格）。
function cp_proto_rank() {
    case "$1" in
        SSLv2 | SSLv3) echo 1 ;;
        TLSv1 | TLSv1.0 | TLS1.0) echo 2 ;;
        TLSv1.1 | TLS1.1) echo 3 ;;
        TLSv1.2 | TLS1.2) echo 4 ;;
        TLSv1.3 | TLS1.3) echo 5 ;;
        *) echo 0 ;;
    esac
}

# crypto policy 名称 → 该 policy 声明的 TLS 下限排序值。
# 取值口径（RHEL 系 back-end）：DEFAULT/NEXT/FUTURE = TLS1.2；LEGACY = TLS1.0；
# EMPTY = 不做限制（SSLv3 级）。未知名称返回 0（调用方必须当"无法判定"处理）。
function cp_policy_floor_rank() {
    case "$1" in
        DEFAULT | DEFAULT:* | NEXT | NEXT:* | FUTURE | FUTURE:* | LEGACY:NO-SHA1) echo 4 ;;
        LEGACY | LEGACY:*) echo 2 ;;
        EMPTY | EMPTY:*) echo 1 ;;
        *) echo 0 ;;
    esac
}

# 把 `openssl ciphers -v` 的生效集合落到 $1；返回 openssl 的 rc。
function cp_dump_ciphers() {
    local out=$1
    local rc=0
    timeout "${CP_CMD_T}" openssl ciphers -v >"${out}" 2>"${out}.err" || rc=$?
    return "${rc}"
}

# 生效集合里出现的最弱协议（排序值最小者）→ 打印排序值与协议名，形如 "1 SSLv3"。
# 集合为空时打印 "0 none"。
function cp_weakest_protocol() {
    local out=$1
    awk '
        {
            proto = $2
            rank = 0
            if (proto == "SSLv2" || proto == "SSLv3") rank = 1
            else if (proto == "TLSv1" || proto == "TLSv1.0") rank = 2
            else if (proto == "TLSv1.1") rank = 3
            else if (proto == "TLSv1.2") rank = 4
            else if (proto == "TLSv1.3") rank = 5
            if (rank == 0) next
            if (best == "" || rank < best) { best = rank; bestp = proto }
            cnt[proto]++
        }
        END {
            if (best == "") { print "0 none"; exit }
            printf "%s %s", best, bestp
        }
    ' "${out}"
}

# 生效集合里低于 TLS1.2 的套件清单（"$1 $2" 两列），用于失败消息举证。
function cp_weak_suites() {
    local out=$1
    awk '$2 == "SSLv2" || $2 == "SSLv3" || $2 == "TLSv1" || $2 == "TLSv1.0" || $2 == "TLSv1.1" { print $1, $2 }' "${out}"
}

# 生效集合里各协议的套件数，形如 "TLSv1.2=29 TLSv1.3=3"。
function cp_protocol_histogram() {
    local out=$1
    awk '{ cnt[$2]++ } END { for (p in cnt) printf "%s=%s ", p, cnt[p] }' "${out}"
    echo
}

# `update-crypto-policies --show` 的取值；工具不存在时返回 127 且 $2 为空。
function cp_policy_show() {
    local out=$1
    local rc=0
    if ! command -v update-crypto-policies >/dev/null 2>&1; then
        : >"${out}"
        return 127
    fi
    timeout "${CP_CMD_T}" update-crypto-policies --show >"${out}" 2>"${out}.err" || rc=$?
    return "${rc}"
}

# openssl 的配置目录（`openssl version -d` 的 OPENSSLDIR），去掉引号。
function cp_openssldir() {
    timeout 30 openssl version -d 2>/dev/null | sed -n 's/^OPENSSLDIR: *"\{0,1\}\([^"]*\)"\{0,1\}$/\1/p'
}
