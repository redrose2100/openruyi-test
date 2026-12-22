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
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   function-test 共用断言库：失败必须变红，并打印期望值、实测值、调用点。
#
# 用法：
#   source "${OET_PATH}/testcases/lib/assert.sh"
#   assert_eq "${actual}" "${expect}" "message"
#
# 设计约束：
#   - 断言失败只累加 exec_result（CHECK_RESULT 的语义），不提前退出，方便一条用例里
#     先拿到全部证据；判红由 main 的 CASE_RESULT 统一做。
#   - 调用点用 BASH_SOURCE[1]/BASH_LINENO[0] 取，直接指向用例脚本里那一行，而不是
#     断言库自身。bash 3 起可用，不需要 BASH_ARGV 或 DEBUG trap。
#   - 禁止把 CHECK_RESULT 的两个比较值都写死：本文件里所有断言都把运行期取值传进去。
# #############################################

# 期望值/实测值/调用点三者必须同时出现，否则失败时无法归因 [S]（脚本问题）还是 [P]。
function _assert_verdict() {
    local ok=$1 actual=$2 expect=$3 message=$4 site=$5
    if [ "${ok}" -eq 1 ]; then
        LOG_INFO "[assert] ok: ${message} expect='${expect}' actual='${actual}' at ${site}"
        return 0
    fi
    LOG_ERROR "[assert] FAIL: ${message}"
    LOG_ERROR "[assert] expected='${expect}' actual='${actual}' at ${site}"
    CHECK_RESULT "${ok}" 1 0 "assertion failed at ${site}: ${message} (expected='${expect}' actual='${actual}')"
    return 0
}

function assert_eq() {
    local actual=$1
    local expect=$2
    local message=${3-unspecified equality check}
    local site="${BASH_SOURCE[1]}:${BASH_LINENO[0]}"
    local ok=0
    [ "${actual}"x = "${expect}"x ] && ok=1
    _assert_verdict "${ok}" "${actual}" "${expect}" "${message}" "${site}"
}

function assert_rc() {
    local actual=$1
    local expect=$2
    local message=${3-unspecified exit-code check}
    local site="${BASH_SOURCE[1]}:${BASH_LINENO[0]}"
    local ok=0
    [ "${actual}"x = "${expect}"x ] && ok=1
    _assert_verdict "${ok}" "${actual}" "${expect}" "${message} (exit code)" "${site}"
}

# assert_contains <file> <fixed-string> <message>
# 用 -F 固定串匹配：被测对象里常含 . * [ 等字符，正则匹配会把"没命中"写成正则语法错误。
function assert_contains() {
    local file=$1
    local pattern=$2
    local message=${3-unspecified content check}
    local site="${BASH_SOURCE[1]}:${BASH_LINENO[0]}"
    local ok=0
    local evidence=""

    if [ ! -r "${file}" ]; then
        evidence="file not readable"
    elif grep -Fq -- "${pattern}" "${file}"; then
        ok=1
        evidence="pattern found"
    else
        # 只取前 20 行证据，避免日志被大文件淹没。
        evidence="first20=$(head -n 20 -- "${file}" 2>/dev/null | tr '\n' '|')"
    fi
    _assert_verdict "${ok}" "${evidence}" "contains '${pattern}' in ${file}" "${message}" "${site}"
}

# 八进制权限归一化：0600 与 600 视为相同，比较时不让前导 0 造成假红。
function _assert_octal_norm() {
    local value=$1
    while [ "${value#0}" != "${value}" ]; do
        value=${value#0}
    done
    [ -z "${value}" ] && value=0
    printf '%s' "${value}"
}

function assert_file_mode() {
    local path=$1
    local expect=$2
    local message=${3-unspecified mode check}
    local site="${BASH_SOURCE[1]}:${BASH_LINENO[0]}"
    local actual=""
    local ok=0

    if [ -e "${path}" ]; then
        actual=$(stat -c '%a' -- "${path}" 2>/dev/null)
    fi
    if [ -n "${actual}" ] &&
        [ "$(_assert_octal_norm "${actual}")" = "$(_assert_octal_norm "${expect}")" ]; then
        ok=1
    fi
    _assert_verdict "${ok}" "${actual:-<missing:${path}>}" "${expect}" "${message}" "${site}"
}

# 前置检查：包/配置缺失按产品缺口判红（exit 1），不用 255 跳过。
function require_root() {
    local uid
    uid=$(id -u)
    if [ "${uid}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: need root (expected uid=0, actual uid=${uid})"
        exit 1
    fi
}

function require_cmd() {
    local cmd missing=""
    for cmd in "$@"; do
        command -v "${cmd}" >/dev/null 2>&1 || missing="${missing} ${cmd}"
    done
    if [ -n "${missing}" ]; then
        LOG_ERROR "Precondition failed: command(s) not found:${missing} (expected all present in PATH, actual command -v returned empty)"
        exit 1
    fi
}

# 包缺失判红：这里只用于"本发行版仓库里应当有"的包，缺包是产品问题。
function require_pkg() {
    local pkg missing=""
    for pkg in "$@"; do
        rpm -q "${pkg}" >/dev/null 2>&1 || missing="${missing} ${pkg}"
    done
    if [ -n "${missing}" ]; then
        LOG_ERROR "Precondition failed: package(s) not installed:${missing} (expected rpm -q success, actual non-zero)"
        exit 1
    fi
}
