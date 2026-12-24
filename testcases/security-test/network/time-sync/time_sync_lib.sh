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
# @Desc   : time-sync 域私有 helper：chrony 配置读取、系统 CA 包拆分。
#           不是用例脚本（_lib.sh 后缀被 check_suite_cases.py 排除）。
#           本文件不放 CHECK_RESULT：判定只写在用例里。
# #############################################

# 系统 CA 包路径：Fedora/openRuyi 系是 /etc/pki/tls/certs/ca-bundle.crt，
# Debian 系是 /etc/ssl/certs/ca-certificates.crt；取第一个存在且非空的。
function tsw2_ca_bundle() {
    local candidate
    for candidate in /etc/pki/tls/certs/ca-bundle.crt /etc/ssl/certs/ca-certificates.crt; do
        if [ -s "${candidate}" ]; then
            printf '%s' "${candidate}"
            return 0
        fi
    done
    printf ''
}

# 把 PEM 包拆成单证书文件，输出拆出的证书数；目录由调用方先建好。
# 参数: $1=PEM 包 $2=输出目录
function tsw2_split_certs() {
    local bundle=$1 outdir=$2
    rm -f "${outdir}"/cert-*.pem 2>/dev/null
    timeout 120 awk -v dir="${outdir}" '
        /BEGIN CERTIFICATE/ { n++; file = sprintf("%s/cert-%04d.pem", dir, n) }
        file != "" { print > file }
        /END CERTIFICATE/ { close(file); file = "" }
        END { print n + 0 }
    ' "${bundle}"
}

# chrony 配置里取所有 server/pool 行（去注释）。
function tsw2_chrony_servers() {
    local conf=$1
    timeout 10 awk '
        /^[[:space:]]*#/ { next }
        $1 == "server" || $1 == "pool" { print }
    ' "${conf}" 2>/dev/null
}

# 是否需要 chrony：机器上以 chrony 为时间同步实现时返回 0。
function tsw2_have_chrony() {
    timeout 30 rpm -q --whatprovides chrony >/dev/null 2>&1
}

# 确保 openssl 可用；缺失判红（证书域全部判定依赖它，且发行版必有 openssl 包）。
function tsw2_require_openssl() {
    if ! command -v openssl >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "openssl") || install_rc=$?
        LOG_INFO "DNF_INSTALL openssl rc=${install_rc}"
    fi
    if ! command -v openssl >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: openssl 不可用; dnf list --available openssl 原文: $(timeout 120 dnf list --available openssl 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
}
