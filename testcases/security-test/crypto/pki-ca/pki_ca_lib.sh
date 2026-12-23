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
# @Desc      :   pki-ca 域私有 helper：本地 CA / 中间证书 / CRL 全部现场构造，
#                只落在 /tmp 域目录里，不写系统信任库（系统 trust store 只读）。
#                文件名以 _lib.sh 结尾，check_suite_cases.py 的孤儿检查按后缀排除；
#                本文件不放 CHECK_RESULT：判定只写在用例里，一例一条。
# #############################################

# 现场构造用到的最大单命令时间上界（契约：外部命令一律 timeout）。
PKI_CMD_T=120
# 自建 CA / 证书的有效期（天）。短有效期 + `/tmp` 域目录，post_test 删除即可。
PKI_DAYS=2

# 前置：openssl 必须可用；缺失先装，装完仍缺才判红（契约：工具缺失先装再判）。
function pki_require_openssl() {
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

# 初始化一个可被 `openssl ca` 驱动的 CA 目录（数据库 + 策略 + 扩展段）。
# 参数: $1=CA 目录（ca.pem/ca.key 之后放这里）
function pki_init_ca_db() {
    local dir=$1
    local rc=0
    timeout "${PKI_CMD_T}" mkdir -p "${dir}/newcerts" || rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "CA 数据库初始化失败: mkdir -p ${dir}/newcerts 期望 rc=0, 实测 rc=${rc}"
        return 1
    fi
    : >"${dir}/index.txt"
    printf '1000\n' >"${dir}/serial"
    printf '1000\n' >"${dir}/crlnumber"
    # openssl ca 需要的配置：database/serial/crlnumber 都要，policy 只校验 CN。
    cat >"${dir}/ca.cnf" <<EOF
[ ca ]
default_ca = CA_default

[ CA_default ]
dir = ${dir}
database = \$dir/index.txt
new_certs_dir = \$dir/newcerts
certificate = \$dir/ca.pem
private_key = \$dir/ca.key
serial = \$dir/serial
crlnumber = \$dir/crlnumber
default_md = sha256
default_days = ${PKI_DAYS}
default_crl_days = ${PKI_DAYS}
policy = policy_any
email_in_dn = no
unique_subject = no
copy_extensions = none

[ policy_any ]
commonName = supplied

[ leaf_ext ]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature,keyEncipherment
extendedKeyUsage = serverAuth

[ inter_ext ]
basicConstraints = critical,CA:TRUE,pathlen:0
keyUsage = critical,keyCertSign,cRLSign

[ no_ca_ext ]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature,keyCertSign,cRLSign
EOF
    if [ ! -s "${dir}/ca.cnf" ]; then
        LOG_ERROR "CA 数据库初始化失败: ${dir}/ca.cnf 为空"
        return 1
    fi
    return 0
}

# 现场生成自签根 CA（CA:TRUE 且 keyCertSign/cRLSign）。
# 参数: $1=CA 目录
# 输出: <dir>/ca.pem <dir>/ca.key <dir>/ca.cnf（已含数据库）
function pki_make_root_ca() {
    local dir=$1
    local rc=0
    pki_init_ca_db "${dir}" || return 1
    timeout "${PKI_CMD_T}" openssl req -x509 -newkey rsa:2048 -nodes \
        -keyout "${dir}/ca.key" -out "${dir}/ca.pem" \
        -days "${PKI_DAYS}" -subj "/CN=openRuyi security test root CA" \
        -addext "basicConstraints=critical,CA:TRUE" \
        -addext "keyUsage=critical,keyCertSign,cRLSign" \
        -sha256 >"${dir}/ca.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ] || [ ! -s "${dir}/ca.pem" ] || [ ! -s "${dir}/ca.key" ]; then
        LOG_ERROR "根 CA 生成失败: openssl req -x509 basicConstraints=CA:TRUE 期望 rc=0 且产出 ca.pem/ca.key, 实测 rc=${rc}: $(tr '\n' ' ' <"${dir}/ca.log" | head -c 600)"
        return 1
    fi
    return 0
}

# 生成叶子证书的密钥与 CSR。
# 参数: $1=输出目录 $2=CN
# 输出: <dir>/key.pem <dir>/cert.csr
function pki_make_csr() {
    local dir=$1 cn=$2
    local rc=0
    timeout "${PKI_CMD_T}" mkdir -p "${dir}" || return 1
    timeout "${PKI_CMD_T}" openssl req -new -newkey rsa:2048 -nodes \
        -keyout "${dir}/key.pem" -out "${dir}/cert.csr" \
        -subj "/CN=${cn}" -sha256 >"${dir}/csr.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ] || [ ! -s "${dir}/cert.csr" ]; then
        LOG_ERROR "CSR 生成失败: openssl req -new -subj /CN=${cn} 期望 rc=0, 实测 rc=${rc}: $(tr '\n' ' ' <"${dir}/csr.log" | head -c 600)"
        return 1
    fi
    return 0
}

# 用 `openssl ca` 从 CA 数据库签发（会写 index.txt，CRL 用例依赖这份状态）。
# 参数: $1=叶子目录 $2=CA 目录 $3=扩展段名（leaf_ext/inter_ext/no_ca_ext）
#       $4/$5=可选的 -startdate/-enddate（形如 20200101000000Z）
# 输出: <leaf>/cert.pem
function pki_ca_sign() {
    local dir=$1 cadir=$2 ext=$3 startdate=${4:-} enddate=${5:-}
    local rc=0
    local -a date_args=()
    if [ -n "${startdate}" ] && [ -n "${enddate}" ]; then
        date_args=(-startdate "${startdate}" -enddate "${enddate}")
    fi
    timeout "${PKI_CMD_T}" openssl ca -batch -notext -config "${cadir}/ca.cnf" \
        -extensions "${ext}" "${date_args[@]}" \
        -in "${dir}/cert.csr" -out "${dir}/cert.pem" \
        >"${dir}/sign.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ] || [ ! -s "${dir}/cert.pem" ]; then
        LOG_ERROR "CA 签发失败: openssl ca -extensions ${ext} ${date_args[*]} 期望 rc=0, 实测 rc=${rc}: $(tr '\n' ' ' <"${dir}/sign.log" | head -c 600)"
        return 1
    fi
    return 0
}

# 用 `openssl x509 -req` 以任意一对证书/私钥当签发者（不查 CA 标志）。
# 用途：构造"中间证书缺 CA:TRUE"的反例——这条链路本身必须能签出来，
# 否则测的是签名失败而不是"CA 标志缺失被拒"。
# 参数: $1=叶子目录 $2=签发者证书 $3=签发者私钥 $4=扩展段所在配置文件 $5=扩展段名
function pki_x509_sign() {
    local dir=$1 issuer_cert=$2 issuer_key=$3 extfile=$4 ext=$5
    local rc=0
    timeout "${PKI_CMD_T}" openssl x509 -req -in "${dir}/cert.csr" \
        -CA "${issuer_cert}" -CAkey "${issuer_key}" -CAcreateserial \
        -days "${PKI_DAYS}" -sha256 -extfile "${extfile}" -extensions "${ext}" \
        -out "${dir}/cert.pem" >"${dir}/sign.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ] || [ ! -s "${dir}/cert.pem" ]; then
        LOG_ERROR "openssl x509 -req 签发失败: 期望 rc=0, 实测 rc=${rc}: $(tr '\n' ' ' <"${dir}/sign.log" | head -c 600)"
        return 1
    fi
    return 0
}

# 在 CA 数据库里吊销一张证书（CRL 用例用）。
function pki_revoke() {
    local cadir=$1 cert=$2
    local rc=0
    timeout "${PKI_CMD_T}" openssl ca -batch -config "${cadir}/ca.cnf" \
        -revoke "${cert}" >"${cadir}/revoke.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "吊销失败: openssl ca -revoke ${cert} 期望 rc=0, 实测 rc=${rc}: $(tr '\n' ' ' <"${cadir}/revoke.log" | head -c 600)"
        return 1
    fi
    return 0
}

# 生成 CRL。
function pki_gencrl() {
    local cadir=$1
    local rc=0
    timeout "${PKI_CMD_T}" openssl ca -batch -config "${cadir}/ca.cnf" -gencrl \
        -out "${cadir}/crl.pem" >"${cadir}/gencrl.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ] || [ ! -s "${cadir}/crl.pem" ]; then
        LOG_ERROR "CRL 生成失败: openssl ca -gencrl 期望 rc=0 且产出 crl.pem, 实测 rc=${rc}: $(tr '\n' ' ' <"${cadir}/gencrl.log" | head -c 600)"
        return 1
    fi
    return 0
}

# 计算证书指纹（sha256，去掉冒号、统一小写），用于和系统信任库比对。
function pki_fingerprint() {
    local cert=$1
    timeout "${PKI_CMD_T}" openssl x509 -in "${cert}" -noout -fingerprint -sha256 2>/dev/null |
        sed -n 's/^.*Fingerprint=//p' | tr -d ':' | tr 'A-F' 'a-f'
}

# 把系统信任库里的每张证书的 sha256 指纹落到 $1，每行 "指纹<TAB>来源文件"。
# 只读：不写 /etc、不跑 update-ca-trust。bundle 用 awk 拆成单张证书再算指纹。
# 返回非 0 表示一个可信来源都没读到（此时"不含测试 CA"不成立：没有对照组）。
function pki_collect_trust_fingerprints() {
    local out=$1
    local dirs=(
        /etc/pki/ca-trust/source
        /etc/pki/ca-trust/extracted/pem
        /etc/pki/tls/certs
        /usr/share/pki/ca-trust-source
        /etc/ssl/certs
        /etc/ssl
        /usr/share/ca-certificates
    )
    local dir file f count=0 split_dir
    : >"${out}"
    split_dir=$(dirname "${out}")
    for dir in "${dirs[@]}"; do
        [ -d "${dir}" ] || continue
        while IFS= read -r file; do
            [ -s "${file}" ] || continue
            # 单张证书文件：openssl 能直接读出指纹。
            if timeout "${PKI_CMD_T}" openssl x509 -in "${file}" -noout >/dev/null 2>&1; then
                f=$(pki_fingerprint "${file}")
                if [ -n "${f}" ]; then
                    printf '%s\t%s\n' "${f}" "${file}" >>"${out}"
                    count=$((count + 1))
                fi
                continue
            fi
            # bundle：把每张 PEM 拆到临时目录再算指纹。
            rm -rf "${split_dir}/bundle"
            mkdir -p "${split_dir}/bundle"
            awk -v outdir="${split_dir}/bundle" '
                /-----BEGIN CERTIFICATE-----/ { n++; want = 1 }
                want { print > (outdir "/cert-" n ".pem") }
                /-----END CERTIFICATE-----/ { want = 0; close(outdir "/cert-" n ".pem") }
            ' "${file}" 2>/dev/null
            while IFS= read -r one; do
                f=$(pki_fingerprint "${one}")
                if [ -n "${f}" ]; then
                    printf '%s\t%s\n' "${f}" "${file}" >>"${out}"
                    count=$((count + 1))
                fi
            done < <(find "${split_dir}/bundle" -maxdepth 1 -name 'cert-*.pem' -type f 2>/dev/null | sort)
            rm -rf "${split_dir}/bundle"
        done < <(find "${dir}" -maxdepth 2 -type f \( -name '*.pem' -o -name '*.crt' -o -name 'ca-bundle*' -o -name '*.0' \) 2>/dev/null | sort)
    done
    LOG_INFO "系统信任库指纹采集: ${count} 张证书, 明细 ${out}"
    [ "${count}" -gt 0 ]
}
