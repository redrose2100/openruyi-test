#!/usr/bin/bash

# Copyright (c) 2026 openRuyi test team. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
# You may obtain a copy of Mulan PSL v2 at:
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Desc   : PAM 读数探针（只读取数，不判定、不改产品配置）
#           每条读数一行 `DIAGPAM PAM.<key> <value>`；每条命令原始输出整块落 LOG_INFO。
# #############################################
#
# 八个 key：身份 PAM.image/PAM.kernel/PAM.rpms，PAM 五条 PAM.encrypt_method/
# PAM.chpasswd_version/PAM.hash_prefix/PAM.hash_len/PAM.cleanup。
# 唯一写机器处是自建自删的 diag-pam-u（useradd -m / userdel -r），不装包、不改
# /etc/login.defs。单条命令失败不中断，该 key 落原因或原始输出后继续；
# run_test 恒返回 0（只读取数套，用例结果恒 0）。

source "$OET_PATH/libs/locallibs/common_lib.sh"

EXECUTE_T=60m

DIAGPAM_OUT=""
DIAGPAM_RC=0
DIAGPAM_RAW=""

# 一条读数一行；多行值用 ; 连接，避免把日志切成多行 key。
function diag_emit() {
    local clean
    clean=$(printf '%s' "$2" | tr '\r\n\t' ';;;' | tr -s ';' | cut -c1-1500)
    clean=${clean#;}
    clean=${clean%;}
    [ -n "${clean}" ] || clean="UNAVAILABLE reason=empty-value"
    printf 'DIAGPAM %s %s\n' "$1" "${clean}"
}

# 跑一条命令（允许管道/命令替换）：结果放 DIAGPAM_OUT/DIAGPAM_RC，并把原始输出
# 整块记进 DIAGPAM_RAW（诊断要看原句，如 chpasswd 的 Invalid ENCRYPT_METHOD value）。
function diag_run() {
    DIAGPAM_OUT=$(bash -c "$1" 2>&1)
    DIAGPAM_RC=$?
    DIAGPAM_RAW="${DIAGPAM_RAW}[pam raw] $1 rc=${DIAGPAM_RC}
${DIAGPAM_OUT}
"
}

# 本组原始输出整块落日志，然后清空累积。
function diag_flush() {
    LOG_INFO "${DIAGPAM_RAW}"
    DIAGPAM_RAW=""
}

# 落刚跑完那条命令的结果：有输出落原文（非零 rc 附尾），空输出落原因，
# 区分“成功但无输出”与“失败且无输出”。
function diag_put() {
    local key=$1
    if [ -z "${DIAGPAM_OUT}" ]; then
        if [ "${DIAGPAM_RC}" -eq 0 ]; then
            diag_emit "${key}" none
        else
            diag_emit "${key}" "UNAVAILABLE reason=no-output rc=${DIAGPAM_RC}"
        fi
    elif [ "${DIAGPAM_RC}" -eq 0 ]; then
        diag_emit "${key}" "${DIAGPAM_OUT}"
    else
        diag_emit "${key}" "${DIAGPAM_OUT} rc=${DIAGPAM_RC}"
    fi
}

# 身份三条：证明这台机器与 v5 那轮跑的是同一镜像同一份用例代码。
function pam_group_identity() {
    diag_run 'set -a; . /etc/os-release && printf "ID=%s VERSION_ID=%s\n" "${ID:-none}" "${VERSION_ID:-none}"'
    if [ "${DIAGPAM_RC}" -eq 0 ] && [ -n "${DIAGPAM_OUT}" ]; then
        diag_put PAM.image
    else
        diag_emit PAM.image "UNAVAILABLE reason=os-release-failed:rc=${DIAGPAM_RC}:${DIAGPAM_OUT}"
    fi

    diag_run 'uname -r'
    diag_put PAM.kernel

    diag_run 'rpm -q shadow-utils libxcrypt 2>&1'
    diag_put PAM.rpms
    diag_flush
}

# PAM 头两条：login.defs 的 ENCRYPT_METHOD 与 chpasswd 版本。login.defs 走三路判定：
# 命中落原行；grep 无匹配（rc=1 且无输出）落 none；其余（文件缺失等）落原句 + rc，
# 不能把“文件读不到”伪装成 none。
function pam_group_config() {
    diag_run "grep -E '^[[:space:]]*ENCRYPT_METHOD' /etc/login.defs 2>&1"
    if [ -n "${DIAGPAM_OUT}" ] && [ "${DIAGPAM_RC}" -eq 0 ]; then
        diag_emit PAM.encrypt_method "${DIAGPAM_OUT}"
    elif [ -z "${DIAGPAM_OUT}" ] && [ "${DIAGPAM_RC}" -eq 1 ]; then
        diag_emit PAM.encrypt_method none
    else
        diag_emit PAM.encrypt_method "UNAVAILABLE reason=login-defs-failed:rc=${DIAGPAM_RC}:${DIAGPAM_OUT}"
    fi

    diag_run 'chpasswd --version 2>&1 | head -1'
    diag_put PAM.chpasswd_version
    diag_flush
}

# 建一个临时用户走一遍 chpasswd，取 shadow 里哈希的前 3 字符与总长度；
# useradd 成功与失败两条路径都必须落到 userdel（同 diag218v5 的 DUMMY.cleanup 写法）。
function pam_group_hash() {
    local hash rc
    diag_run 'useradd -m diag-pam-u 2>&1'
    if [ "${DIAGPAM_RC}" -ne 0 ]; then
        diag_emit PAM.hash_prefix "UNAVAILABLE reason=useradd-failed:${DIAGPAM_RC}"
        diag_emit PAM.hash_len "UNAVAILABLE reason=useradd-failed:${DIAGPAM_RC}"
        pam_cleanup_user
        return 0
    fi

    diag_run "printf 'diag-pam-u:DiagPass@123\n' | chpasswd 2>&1"
    # 只读一次 shadow：pipefail 让 cut 之后仍拿到 getent 的返回码，前缀与长度同源。
    diag_run 'set -o pipefail; getent shadow diag-pam-u | cut -d: -f2'
    hash=${DIAGPAM_OUT}
    rc=${DIAGPAM_RC}
    if [ "${rc}" -ne 0 ]; then
        diag_emit PAM.hash_prefix "UNAVAILABLE reason=getent-failed:${rc}"
        diag_emit PAM.hash_len "UNAVAILABLE reason=getent-failed:${rc}"
    elif [ -n "${hash}" ]; then
        diag_emit PAM.hash_prefix "$(printf '%s' "${hash}" | cut -c1-3)"
        diag_emit PAM.hash_len "${#hash}"
    else
        diag_emit PAM.hash_prefix "UNAVAILABLE reason=shadow-empty"
        diag_emit PAM.hash_len "UNAVAILABLE reason=shadow-empty"
    fi
    pam_cleanup_user
}

# 清理：先落整块原始输出再落 rc；由 pam_group_hash 的两条路径各调用一次。
function pam_cleanup_user() {
    local rc
    diag_run 'userdel -r diag-pam-u 2>&1'
    rc=${DIAGPAM_RC}
    diag_flush
    diag_emit PAM.cleanup "rc=${rc}"
}

function run_test() {
    LOG_INFO "Start pam collection."
    pam_group_identity
    pam_group_config
    pam_group_hash
    LOG_INFO "Finish pam collection."
    return 0
}

function post_test() {
    LOG_INFO "start environment cleanup."
    # 组内已自删；这里只兜底，防止中途中断留下 diag-pam-u。
    userdel -r diag-pam-u >/dev/null 2>&1
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
