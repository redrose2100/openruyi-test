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
# @Desc      :   crypto-tls 域私有 helper：证书现场生成 + 本地 s_server 生命周期。
#                不是用例脚本（文件名以 _lib.sh 结尾，check_suite_cases.py 的孤儿检查按
#                后缀排除）。本文件不放 CHECK_RESULT：判定只写在用例里，一例一条。
# #############################################

# 本地握手只用回环地址，不触外网（契约：禁外站，127.0.0.1 可以）。
TLS_HOST="127.0.0.1"
TLS_PORT=""
TLS_SERVER_PID=""
TLS_SERVER_LOG=""

# 前置：openssl 必须可用；缺失先装，装完仍缺才判红（契约：工具缺失先装再判）。
# 失败走 exit 1（前置红），不用 CHECK_RESULT，避免一例多条判定。
function tls_require_openssl() {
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

# 现场生成自签证书（CN 与 SAN 都给 localhost/127.0.0.1）。
# 参数: $1=目录 $2=CN $3=有效天数（可为负，用于过期证书）
# 输出: <dir>/cert.pem <dir>/key.pem
function tls_make_selfsigned() {
    local dir=$1 cn=$2 days=$3
    local rc=0
    mkdir -p "${dir}"
    timeout 120 openssl req -x509 -newkey rsa:2048 -nodes \
        -keyout "${dir}/key.pem" -out "${dir}/cert.pem" \
        -days "${days}" -subj "/CN=${cn}" \
        -addext "subjectAltName=DNS:${cn},IP:127.0.0.1" \
        >"${dir}/req.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "证书生成失败: openssl req -x509 -days ${days} -subj /CN=${cn} 期望 rc=0, 实测 rc=${rc}: $(tr '\n' ' ' <"${dir}/req.log" | head -c 600)"
        return 1
    fi
    if [ ! -s "${dir}/cert.pem" ] || [ ! -s "${dir}/key.pem" ]; then
        LOG_ERROR "证书生成失败: ${dir}/cert.pem 或 key.pem 为空"
        return 1
    fi
    return 0
}

# 现场生成本地 CA（basicConstraints=CA:TRUE，否则签名出来的链无法 verify）。
# 输出: <dir>/ca.pem <dir>/ca.key
function tls_make_ca() {
    local dir=$1
    local rc=0
    mkdir -p "${dir}"
    timeout 120 openssl req -x509 -newkey rsa:2048 -nodes \
        -keyout "${dir}/ca.key" -out "${dir}/ca.pem" \
        -days 2 -subj "/CN=openRuyi security test CA" \
        -addext "basicConstraints=critical,CA:TRUE" \
        -addext "keyUsage=critical,keyCertSign,cRLSign" \
        >"${dir}/ca.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ] || [ ! -s "${dir}/ca.pem" ]; then
        LOG_ERROR "本地 CA 生成失败: openssl req -x509 basicConstraints=CA:TRUE 期望 rc=0, 实测 rc=${rc}: $(tr '\n' ' ' <"${dir}/ca.log" | head -c 600)"
        return 1
    fi
    return 0
}

# 生成一张有效期已经结束的证书（verify 必须报 expired）。
# `openssl req -x509 -days -1` 在 OpenSSL 3 被拒（Non-positive number "-1"），
# 所以走 openssl ca 的 -startdate/-enddate（1.1.1+ 都支持，与版本无关）。
# 输出: <dir>/cert.pem <dir>/key.pem
function tls_make_expired() {
    local dir=$1 cadir=$2
    local rc=0
    mkdir -p "${dir}/newcerts"
    : >"${dir}/index.txt"
    echo 1000 >"${dir}/serial"
    cat >"${dir}/ca.cnf" <<EOF
[ ca ]
default_ca = CA_default
[ CA_default ]
dir = ${dir}
database = \$dir/index.txt
new_certs_dir = \$dir/newcerts
serial = \$dir/serial
default_md = sha256
policy = policy_any
email_in_dn = no
unique_subject = no
copy_extensions = none
[ policy_any ]
commonName = supplied
EOF
    timeout 120 openssl req -newkey rsa:2048 -nodes \
        -keyout "${dir}/key.pem" -out "${dir}/req.csr" -subj "/CN=localhost" \
        >"${dir}/req.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "过期证书生成失败: openssl req -new 期望 rc=0, 实测 rc=${rc}: $(tr '\n' ' ' <"${dir}/req.log" | head -c 600)"
        return 1
    fi
    timeout 120 openssl ca -batch -config "${dir}/ca.cnf" \
        -cert "${cadir}/ca.pem" -keyfile "${cadir}/ca.key" \
        -in "${dir}/req.csr" -out "${dir}/cert.pem" \
        -startdate 20200101000000Z -enddate 20200201000000Z \
        >"${dir}/ca.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ] || [ ! -s "${dir}/cert.pem" ]; then
        LOG_ERROR "过期证书生成失败: openssl ca -startdate 20200101000000Z -enddate 20200201000000Z 期望 rc=0, 实测 rc=${rc}: $(tr '\n' ' ' <"${dir}/ca.log" | head -c 600)"
        return 1
    fi
    return 0
}

# 用本地 CA 签发叶子证书，SAN 写 CN。
# 参数: $1=输出目录 $2=CN $3=CA 目录
# 输出: <dir>/cert.pem <dir>/key.pem
function tls_make_signed() {
    local dir=$1 cn=$2 cadir=$3
    local rc=0
    mkdir -p "${dir}"
    printf 'basicConstraints=critical,CA:FALSE\nsubjectAltName=DNS:%s\nextendedKeyUsage=serverAuth\n' \
        "${cn}" >"${dir}/ext.cnf"
    timeout 120 openssl req -newkey rsa:2048 -nodes \
        -keyout "${dir}/key.pem" -out "${dir}/cert.csr" \
        -subj "/CN=${cn}" >"${dir}/csr.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "签发请求生成失败: openssl req -new -subj /CN=${cn} 期望 rc=0, 实测 rc=${rc}: $(tr '\n' ' ' <"${dir}/csr.log" | head -c 600)"
        return 1
    fi
    timeout 120 openssl x509 -req -in "${dir}/cert.csr" \
        -CA "${cadir}/ca.pem" -CAkey "${cadir}/ca.key" -CAcreateserial \
        -days 2 -out "${dir}/cert.pem" -extfile "${dir}/ext.cnf" \
        >"${dir}/sign.log" 2>&1 || rc=$?
    if [ "${rc}" -ne 0 ] || [ ! -s "${dir}/cert.pem" ]; then
        LOG_ERROR "CA 签发失败: openssl x509 -req -CA ca.pem 期望 rc=0, 实测 rc=${rc}: $(tr '\n' ' ' <"${dir}/sign.log" | head -c 600)"
        return 1
    fi
    return 0
}

# 端口就绪探测：用 s_client 真连一次（不钉版本，由双方协商），不依赖
# ss/netstat / /dev/tcp（procps 在 riscv64 上不全，部分 bash 构建也没有 net 重定向）。
function tls_port_open() {
    local port=$1
    timeout 10 openssl s_client -connect "${TLS_HOST}:${port}" \
        </dev/null >/dev/null 2>&1
    return $?
}

# 启动本地 s_server 并等到端口可连。端口从 20000+PID%20000 起逐个试，最多 20 个。
# 参数: $1=cert.pem $2=key.pem $3=日志文件
# 成功: 设置 TLS_PORT / TLS_SERVER_PID / TLS_SERVER_LOG 并返回 0
function tls_start_server() {
    local cert=$1 key=$2 log=$3
    local attempt base port pid
    TLS_SERVER_LOG="${log}"
    base=$((20000 + ($$ % 20000)))
    for attempt in $(seq 0 19); do
        port=$((base + attempt))
        if [ "${port}" -gt 65000 ]; then
            port=$((20000 + attempt))
        fi
        # 300 秒只是外部命令的上界（契约要求外部命令都带 timeout），实际生命周期由
        # post_test 的 tls_stop_server 结束；给 60 会在慢机上把服务器提前掐掉。
        timeout 300 openssl s_server -accept "${TLS_HOST}:${port}" \
            -cert "${cert}" -key "${key}" -quiet -naccept 32 \
            >>"${log}" 2>&1 &
        pid=$!
        local waited=0
        while [ "${waited}" -lt 50 ]; do
            if ! kill -0 "${pid}" 2>/dev/null; then
                break
            fi
            if tls_port_open "${port}"; then
                TLS_PORT="${port}"
                TLS_SERVER_PID="${pid}"
                LOG_INFO "本地 s_server 就绪: ${TLS_HOST}:${port} pid=${pid} (第 $((attempt + 1)) 次尝试)"
                return 0
            fi
            sleep 0.2
            waited=$((waited + 1))
        done
        kill -9 "${pid}" 2>/dev/null
        wait "${pid}" 2>/dev/null
        LOG_WARN "端口 ${port} 未能就绪, 换下一个端口"
    done
    LOG_ERROR "本地 s_server 启动失败: 连续 20 个端口都未就绪, 日志尾部: $(tail -n 10 "${log}" 2>/dev/null | tr '\n' ' ' | head -c 600)"
    return 1
}

# 停 s_server：先 TERM 再 KILL，等进程真的消失（避免 post_test 之后残留）。
function tls_stop_server() {
    local pid=${TLS_SERVER_PID}
    [ -n "${pid}" ] || return 0
    kill -TERM "${pid}" 2>/dev/null
    local waited=0
    while [ "${waited}" -lt 25 ]; do
        kill -0 "${pid}" 2>/dev/null || return 0
        sleep 0.2
        waited=$((waited + 1))
    done
    kill -9 "${pid}" 2>/dev/null
    wait "${pid}" 2>/dev/null
    return 0
}

# 跑一次 s_client 握手，全部输出落到 $4（stdout+stderr），返回 s_client 的 rc。
# 参数: $1=端口 $2=输出文件 $3...=额外的 s_client 参数
function tls_handshake() {
    local port=$1 out=$2
    shift 2
    timeout 30 openssl s_client -connect "${TLS_HOST}:${port}" "$@" \
        </dev/null >"${out}" 2>&1
    return $?
}

# 从 `openssl s_client -help` 里判断某个选项是否可用；可用时打印该选项，否则打印空。
# OpenSSL 3.5 删掉了 -tls1_0 / -ssl3（-tls1 与 -min_protocol/-max_protocol 仍在），
# 用例必须先按本机能力选参数，否则"Unknown option"会被误当成"协议被拒"。
function tls_client_flag() {
    local flag=$1 help
    help=$(timeout 10 openssl s_client -help 2>&1)
    if printf '%s' "${help}" | grep -q -- "${flag}"; then
        printf '%s' "${flag}"
    fi
    return 0
}

# "必须握手失败"的统一判定，避免六个用例各写一套分类逻辑。
# 参数: $1=s_client 退出码 $2=输出文件
# 输出: TLS_REJECT_RESULT=0 表示"确实被拒绝"（通过）；1 表示断言不成立
#       TLS_REJECT_DETAIL 是给人看的原因分类
# 只要能证明"是因为客户端连会话都没建起来"（连不上 / 不认识参数）就不算拒绝成立；
# 客户端在本机就禁用该协议/算法（编译期或安全级别）时计入通过，但要写明口径。
function tls_judge_rejection() {
    local rc=$1 out=$2
    TLS_REJECT_RESULT=1
    if grep -qiE 'Connection refused|connect:errno|No route to host|Connection reset by peer' "${out}"; then
        TLS_REJECT_DETAIL="服务端不可达(rc=${rc})，拒绝不是协议层结论"
        return 0
    fi
    if [ "${rc}" -eq 0 ]; then
        TLS_REJECT_DETAIL="握手成功(rc=0)，期望被拒绝"
        return 0
    fi
    if grep -qiE 'Unknown option' "${out}"; then
        TLS_REJECT_DETAIL="客户端不认识该参数(rc=${rc})，未真正发起协商"
        return 0
    fi
    TLS_REJECT_RESULT=0
    if grep -qiE 'no protocols available|unsupported protocol|no ciphers available|no cipher match|no suitable signature algorithm|no shared cipher' "${out}"; then
        TLS_REJECT_DETAIL="本机 openssl 已禁用该协议/算法(编译期或安全级别)，协商无法建立"
    else
        TLS_REJECT_DETAIL="协商被拒(服务端 alert 或版本不匹配)"
    fi
    return 0
}

# 服务器活着且可用（正向对照）：默认策略下 TLS1.2 必须能握手成功。
# 用于排除"端口没人听"导致的假通过：所有"必须拒绝"的断言之前都先过这一关。
function tls_control_handshake() {
    local out=$1
    local rc=0
    tls_handshake "${TLS_PORT}" "${out}" -tls1_2 || rc=$?
    if [ "${rc}" -ne 0 ] || ! grep -qiE 'Protocol[[:space:]]*:[[:space:]]*TLSv1\.2' "${out}"; then
        LOG_ERROR "前置校验失败: 正向对照 TLS1.2 握手未成功 (期望 rc=0 且协商 TLSv1.2, 实测 rc=${rc}), 输出: $(tr '\n' ' ' <"${out}" | head -c 600)"
        exit 1
    fi
    LOG_INFO "正向对照通过: TLS1.2 可协商"
}
