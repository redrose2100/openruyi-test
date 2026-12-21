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
# @Date      :   2026-12-21
# @License   :   Mulan PSL v2
# @Desc      :   Security test: every SUID ELF on the root filesystem is PIE and has GNU_RELRO
# @TC        :   TC-SEC-BH-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=240
TEST_DIR="/tmp/security_binary_hardening_07_suid"

# 抽样口径：本用例不抽样。校验对象是 / 上全部 SUID 文件（find -xdev，不跨挂载点），
# 其中 ELF 的每个都必须满足 PIE + GNU_RELRO。

# ELF 魔数 7f 45 4c 46。SUID 二进制会被 file -b 打成 "setuid ELF 64-bit ..."，
# 所以这里不能按 file 输出的首词分类（那样真实镜像上一个都数不到），直接读文件头。
ELF_MAGIC=$'\x7fELF'

function is_elf_magic() {
    local magic=""
    IFS= read -r -n 4 magic <"$1" 2>/dev/null || true
    test "${magic}" = "${ELF_MAGIC}"
}

# SUID 位判定：stat -c '%a' 的八进制权限里 owner 的 04000 位必须为 1
# （4755 / 4711 / 6755 都算；755、1755 不算）。只看 find -perm -4000 不够，
# 这里对每个要计入的文件再确认一次真实权限位。
function has_suid_bit() {
    local raw=$1 num
    case "${raw}" in
        "" | *[!0-7]*) return 1 ;;
    esac
    num=$((8#${raw}))
    (( (num & 04000) != 0 ))
}

function elf_is_pie() {
    timeout 20 readelf -hW "$1" 2>/dev/null | grep -qE '^[[:space:]]*Type:[[:space:]]+DYN'
}

function elf_has_gnu_relro() {
    timeout 20 readelf -lW "$1" 2>/dev/null | grep -q 'GNU_RELRO'
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"

    # binutils 是测试依赖（readelf 由它提供），不假定镜像自带；装不上就判红。
    # 用子 shell 包住，把 DNF_INSTALL 内部的 255(包不存在) 也归一成本用例的红。
    install_rc=0
    (DNF_INSTALL "binutils") || install_rc=$?
    if [ "${install_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: DNF_INSTALL binutils 未成功 (期望 dnf -y install binutils 成功, 实测 rc=${install_rc}), readelf 不可用"
        exit 1
    fi

    local tool missing_tool=""
    for tool in find file readelf stat; do
        command -v "${tool}" >/dev/null 2>&1 || { missing_tool="${tool}"; break; }
    done
    if [ -n "${missing_tool}" ]; then
        LOG_ERROR "前置校验失败: ${missing_tool} 缺失, 无法枚举并判定 SUID ELF (期望 command -v ${missing_tool} 有输出, 实测为空; binutils 已尝试安装)"
        exit 1
    fi

    if ! timeout 120 find / -xdev -perm -4000 -type f >"${TEST_DIR}/suid-files.txt" 2>"${TEST_DIR}/find.err"; then
        LOG_ERROR "前置校验失败: find / -xdev -perm -4000 -type f 应成功枚举 SUID 文件 (期望 rc=0, 实测 rc 非 0) stderr='$(tail -n 3 "${TEST_DIR}/find.err" | tr '\n' ' ')'"
        exit 1
    fi
    LOG_INFO "SUID 文件 $(wc -l <"${TEST_DIR}/suid-files.txt") 个, 清单 ${TEST_DIR}/suid-files.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    local suid_file file_desc mode_raw suid_elf=0
    : >"${TEST_DIR}/suid-elf.txt"
    : >"${TEST_DIR}/suid-elf-mode.txt"
    : >"${TEST_DIR}/suid-skip.txt"
    : >"${TEST_DIR}/suid-elf-bad.txt"
    while IFS= read -r suid_file; do
        mode_raw=$(timeout 20 stat -c '%a' -- "${suid_file}" 2>/dev/null)
        # 计入 "SUID ELF" 要同时满足两条：ELF 魔数 + 权限带 SUID 位。
        # 判定不用 file 输出的首词：SUID 二进制是 "setuid ELF ..."，按 ELF* 开头
        # 匹配会把整类 SUID 文件丢掉（真实镜像上表现为 0 个的假红）。
        if ! is_elf_magic "${suid_file}"; then
            file_desc=$(timeout 20 file -b -- "${suid_file}" 2>/dev/null | head -c 120)
            printf '跳过非 ELF SUID 文件: %s (mode=%s file: %s)\n' "${suid_file}" "${mode_raw:-未知}" "${file_desc}" >>"${TEST_DIR}/suid-skip.txt"
            continue
        fi
        if ! has_suid_bit "${mode_raw}"; then
            printf '跳过未带 SUID 位的 ELF: %s (mode=%s)\n' "${suid_file}" "${mode_raw:-未知}" >>"${TEST_DIR}/suid-skip.txt"
            continue
        fi
        suid_elf=$((suid_elf + 1))
        printf '%s\n' "${suid_file}" >>"${TEST_DIR}/suid-elf.txt"
        printf 'SUID ELF: %s (mode=%s)\n' "${suid_file}" "${mode_raw}" >>"${TEST_DIR}/suid-elf-mode.txt"
        if ! elf_is_pie "${suid_file}"; then
            printf '%s: 非 PIE (%s)\n' "${suid_file}" "$(timeout 20 readelf -hW "${suid_file}" 2>/dev/null | awk -F: '/Type:/ { print $2; exit }' | sed 's/^ *//')" >>"${TEST_DIR}/suid-elf-bad.txt"
            continue
        fi
        if ! elf_has_gnu_relro "${suid_file}"; then
            printf '%s: 缺 GNU_RELRO\n' "${suid_file}" >>"${TEST_DIR}/suid-elf-bad.txt"
        fi
    done <"${TEST_DIR}/suid-files.txt"

    # 日志调用次数与文件数无关：计入清单（带原始 mode）与跳过清单各一次性输出，
    # 明细只落文件。mugen 的 LOG_INFO 每次 fork python3（实测约 1s/次），
    # 逐文件打日志会随文件数线性拖慢用例。
    LOG_INFO "SUID ELF ${suid_elf} 个 (清单 ${TEST_DIR}/suid-elf.txt), 每个都需满足 ELF 魔数 + SUID 位 + PIE + GNU_RELRO"$'\n'"$(cat "${TEST_DIR}/suid-elf-mode.txt")"
    if [ -s "${TEST_DIR}/suid-skip.txt" ]; then
        LOG_INFO "跳过 $(wc -l <"${TEST_DIR}/suid-skip.txt") 个 SUID 候选 (非 ELF 或无 SUID 位), 明细 ${TEST_DIR}/suid-skip.txt"$'\n'"$(cat "${TEST_DIR}/suid-skip.txt")"
    fi
    if [ -s "${TEST_DIR}/suid-elf-bad.txt" ]; then
        LOG_INFO "SUID 加固不达标 $(wc -l <"${TEST_DIR}/suid-elf-bad.txt") 个 (明细 ${TEST_DIR}/suid-elf-bad.txt)"$'\n'"$(cat "${TEST_DIR}/suid-elf-bad.txt")"
    fi

    # 一个检查点：必须有 SUID ELF 可验证（否则是空集合的假绿），且每个都达标。
    test "${suid_elf}" -ge 1 && test ! -s "${TEST_DIR}/suid-elf-bad.txt"
    CHECK_RESULT $? 0 0 "SUID ELF 期望至少 1 个且每个都满足 PIE + GNU_RELRO, 实测 SUID ELF ${suid_elf} 个, 不达标: $(tr '\n' ' ' <"${TEST_DIR}/suid-elf-bad.txt" | head -c 500)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
