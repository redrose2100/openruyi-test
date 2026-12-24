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
# @Desc   : supply-chain-w2 域私有 helper：包清单取样、rpm 签名字段解析、SBOM 生成。
#           不是用例脚本（_lib.sh 后缀被 check_suite_cases.py 排除）。
#           本文件不放 CHECK_RESULT：一例一条判定只写在用例里。
# #############################################

# 复用 S2 已入库的 dnf 生效配置读取与等距抽样，不复制第二套约定。
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

# 前置：rpm 可用且 rpmdb 可读。缺失判红（环境装了发行版就必然有 rpm）。
function scw2_require_rpm() {
    if ! command -v rpm >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: rpm 命令不存在 (期望 rpm 可用, 实测 command -v rpm 为空)"
        exit 1
    fi
    if ! timeout 60 rpm -qa >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: rpmdb 不可读 (期望 rpm -qa rc=0, 实测 rc≠0)"
        exit 1
    fi
}

# 把已安装包名排序去重写成清单，供等距抽样使用。
# 参数: $1=输出文件
function scw2_installed_names() {
    local out=$1
    timeout 120 rpm -qa --qf '%{NAME}\n' | sort -u >"${out}"
    if [ ! -s "${out}" ]; then
        LOG_ERROR "前置缺失: rpm -qa 返回 0 个包 (期望非空 rpmdb, 实测 0 行)"
        exit 1
    fi
}

# 取所有已安装包的签名段：每行 "包名<TAB>签名描述"。
# rpm 对未签名包输出 "(none)"。
function scw2_sig_fields() {
    local out=$1
    timeout 180 rpm -qa --qf '%{NAME}\t%{SIGPGP:pgpsig}\n' >"${out}"
    if [ ! -s "${out}" ]; then
        LOG_ERROR "前置缺失: rpm -qa 的签名字段为空 (期望每包一行, 实测 0 行)"
        exit 1
    fi
}

# 从 "RSA/SHA256, Fri ... , Key ID 1234abcd" 里取摘要算法名（大写）。
# 参数: $1=签名描述
function scw2_sig_digest() {
    printf '%s' "$1" | awk -F'[/,]' '{print toupper($2)}' | tr -d ' '
}

# 从签名描述里取 Key ID（小写 8 位十六进制）；取不到打印空。
function scw2_sig_keyid() {
    printf '%s' "$1" | sed -n 's/.*Key ID \([0-9a-fA-F]\{8\}\).*/\1/p' | tr '[:upper:]' '[:lower:]'
}

# 下载抽样包并生成 SBOM。成功时把 <pkg>.sbom.json 落在 $1 目录，打印已生成清单。
# 参数: $1=工作目录 $2=取样数
function scw2_build_sboms() {
    local dir=$1 want=$2 pkg rpmfile
    local names="${dir}/all-names.txt" sample="${dir}/sample.txt" rpms="${dir}/rpms"
    mkdir -p "${rpms}"
    scw2_installed_names "${names}"
    supply_sample_to_file "${want}" "${names}" "${sample}"
    LOG_INFO "SBOM 取样 $(wc -l <"${sample}") 个包: $(tr '\n' ' ' <"${sample}")"
    if ! supply_download_pkgs "${rpms}" "${sample}" "${dir}/dnf-download.log"; then
        LOG_WARN "dnf download 部分失败: $(tail -n 5 "${dir}/dnf-download.log" 2>/dev/null | tr '\n' '|' | head -c 400)"
    fi
    : >"${dir}/sbom-made.txt"
    while read -r pkg; do
        [ -n "${pkg}" ] || continue
        rpmfile=$(find "${rpms}" -maxdepth 1 -name "${pkg}-[0-9]*.rpm" | head -n 1)
        if [ -z "${rpmfile}" ]; then
            LOG_WARN "取样包 ${pkg} 没有下载到 rpm 文件"
            continue
        fi
        if supply_generate_sbom "${rpmfile}" "${dir}/${pkg}.sbom.json"; then
            printf '%s\n' "${pkg}" >>"${dir}/sbom-made.txt"
        else
            LOG_WARN "取样包 ${pkg} 的 SBOM 生成失败"
        fi
    done <"${sample}"
    LOG_INFO "成功生成 SBOM 的包: $(tr '\n' ' ' <"${dir}/sbom-made.txt")"
}

# 要求 gpg 可用；不在就装（包名 gnupg2），装完仍无则判红。
function scw2_require_gpg() {
    if command -v gpg >/dev/null 2>&1; then
        return 0
    fi
    local install_rc=0
    (DNF_INSTALL "gnupg2") || install_rc=$?
    LOG_INFO "DNF_INSTALL gnupg2 rc=${install_rc}"
    if ! command -v gpg >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: gpg 不可用 (期望 gnupg2 安装后 command -v gpg 非空, 实测为空); dnf list --available gnupg2 原文: $(timeout 120 dnf list --available gnupg2 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
}
