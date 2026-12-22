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
# @Desc      :   Security test: sampled ELF binaries keep a Full RELRO coverage at or above the recorded baseline
# @TC        :   TC-SEC-BH-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=240
TEST_DIR="/tmp/security_binary_hardening_02_relro"

# 抽样口径（与其它 BH 用例保持一致，改动必须整组同步）：
#   * 包清单来源: openRuyi os 镜像 baseos 必装包 bash / coreutils / util-linux /
#     systemd，加上 openssh-server（镜像装了才参与，未装只告警跳过）。
#   * 只取 %{_bindir}、%{_sbindir}、%{_libexecdir} 下的条目，readlink -f 解析真实
#     目标、只留普通文件、去重，再用 file -b 逐个判定 ELF，按路径排序取前 200 个，
#     同一镜像上可复现。
#   * 命中数低于 SAMPLE_MIN 视为解析或环境回归：前置判红，不允许在极小样本上算覆盖率。
SAMPLE_PKGS="bash coreutils util-linux systemd openssh-server"
SAMPLE_LIMIT=200
SAMPLE_MIN=100
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BASELINE_FILE="${SCRIPT_DIR}/baseline/coverage.txt"

# 基线文件缺键或缺失时直接判红，绝不使用魔法阈值或占位值。
function load_baseline() {
    local key=$1 value
    BASELINE_VAL=""
    if [ ! -f "${BASELINE_FILE}" ]; then
        LOG_ERROR "缺少基线文件 ${BASELINE_FILE}: 期望调用方在实机采数后按 baseline/README 的格式提供, 实测文件不存在"
        exit 1
    fi
    # 基线文件第一行是 "# sample_total=... sampled=... image=... date=..." 注释，
    # 只从非注释行取 key=value，注释里的 sampled= 之类不会被当成阈值。
    value=$(grep -v '^[[:space:]]*#' "${BASELINE_FILE}" | grep -oE "(^|[[:space:]])${key}=[0-9]+(\.[0-9]+)?" | tail -n 1 | sed 's/.*=//')
    if [ -z "${value}" ]; then
        LOG_ERROR "基线文件 ${BASELINE_FILE} 缺少键 ${key}= (期望形如 '${key}=NN.N'), 实测内容: $(tr '\n' ' ' <"${BASELINE_FILE}" | head -c 300)"
        exit 1
    fi
    BASELINE_VAL="${value}"
}

function percent() {
    awk -v count="$1" -v total="$2" 'BEGIN { if (total + 0 <= 0) { print "0.0"; exit } printf "%.1f", 100.0 * count / total }'
}

function collect_elf_list() {
    local pkg path target file_fail_path="" file_fail_rc=0
    local -a candidates

    : >"${TEST_DIR}/candidates.txt"
    for pkg in ${SAMPLE_PKGS}; do
        if ! timeout 30 rpm -q "${pkg}" >/dev/null 2>&1; then
            LOG_WARN "抽样包 ${pkg} 未安装, 从抽样口径中跳过"
            continue
        fi
        if ! timeout 60 rpm -ql "${pkg}" >>"${TEST_DIR}/candidates.txt" 2>"${TEST_DIR}/rpm-ql.err"; then
            LOG_ERROR "前置校验失败: rpm -ql ${pkg} 应成功列出文件 (期望 rc=0, 实测 rc 非 0) stderr='$(tail -n 3 "${TEST_DIR}/rpm-ql.err" | tr '\n' ' ')'"
            exit 1
        fi
    done

    # rpm -ql 会把 /usr/bin/halt 之类的软链接也列出来；readlink -f 解析到真实目标
    # （目标可能落在抽样目录之外，例如 /usr/bin/init -> ../lib/systemd/systemd），
    # 只保留解析后的普通文件，再 sort -u 去重。
    {
        while IFS= read -r path; do
            case "${path}" in
                /usr/bin/* | /bin/* | /usr/sbin/* | /sbin/* | /usr/libexec/* | /usr/lib/libexec/*) ;;
                *) continue ;;
            esac
            target=$(readlink -f -- "${path}" 2>/dev/null)
            test -n "${target}" && test -f "${target}" && printf '%s\n' "${target}"
        done < <(LC_ALL=C sort -u "${TEST_DIR}/candidates.txt")
    } | LC_ALL=C sort -u >"${TEST_DIR}/paths.txt"

    mapfile -t candidates <"${TEST_DIR}/paths.txt"
    if [ "${#candidates[@]}" -eq 0 ]; then
        LOG_ERROR "扫描失败: 命令 'rpm -ql {${SAMPLE_PKGS}} -> readlink -f -> sort -u' 没有产出任何候选普通文件 (期望至少 1 个, 实测 0 个), stderr='$(tail -n 3 "${TEST_DIR}/rpm-ql.err" | tr '\n' ' ')'"
        exit 1
    fi

    # 逐个文件用 file -b 判定：-b 输出不带路径前缀，也不做列对齐填充。
    # 判定用 *ELF* 而不是首词 ELF：SUID/SGID 二进制会被打成 "setuid ELF ..."，
    # 按 ^ELF 匹配会把它们整类丢掉。批量 file 会按最长文件名补齐空格
    # （"/usr/bin/[:      ELF ..."），用 ": ELF " 去切只命中一行，整份样本会
    # 塌缩成 1 个二进制，这里刻意不用那种写法。
    : >"${TEST_DIR}/elf-all.txt"
    while IFS= read -r path; do
        description=$(timeout 20 file -b -- "${path}" 2>"${TEST_DIR}/file.err")
        file_rc=$?
        if [ "${file_rc}" -ne 0 ]; then
            # 失败信息在循环外打一次：LOG_* 是一次 fork python3 的开销，不放进 per-file 循环。
            file_fail_path="${path}"
            file_fail_rc="${file_rc}"
            break
        fi
        case "${description}" in
            *ELF*) printf '%s\n' "${path}" >>"${TEST_DIR}/elf-all.txt" ;;
        esac
    done <"${TEST_DIR}/paths.txt"
    if [ -n "${file_fail_path}" ]; then
        LOG_ERROR "扫描失败: 命令 'file -b -- ${file_fail_path}' 未成功 (期望 rc=0, 实测 rc=${file_fail_rc}), stderr='$(tail -n 1 "${TEST_DIR}/file.err" | tr '\n' ' ')'"
        exit 1
    fi

    LC_ALL=C sort -u "${TEST_DIR}/elf-all.txt" | head -n "${SAMPLE_LIMIT}" >"${TEST_DIR}/elf.list"
    SAMPLED_TOTAL=$(wc -l <"${TEST_DIR}/elf.list")
    # 日志调用次数必须与样本量无关：mugen 的 LOG_INFO 每次要 fork python3 mugen_log.py
    # （实测约 1s/次），按文件逐行打日志会让 200 个样本多花约 200s，直接把 240s 撑爆。
    # 这里一次输出"总数 + 整份清单"，清单仍落 ${TEST_DIR}/elf.list 供事后核对。
    LOG_INFO "ELF 抽样清单: ${SAMPLED_TOTAL} 个 (候选 ${#candidates[@]} 个, 上限 ${SAMPLE_LIMIT}), 清单文件 ${TEST_DIR}/elf.list"$'\n'"$(sed 's|^|  抽样 ELF: |' "${TEST_DIR}/elf.list")"
    if [ "${SAMPLED_TOTAL}" -eq 0 ]; then
        LOG_ERROR "扫描失败: 命令 'file -b -- <path>' 对 ${#candidates[@]} 个候选全部判为非 ELF (期望至少 1 个 ELF, 实测 0 个), stderr='$(tail -n 1 "${TEST_DIR}/file.err" | tr '\n' ' ')'"
        exit 1
    fi
    if [ "${SAMPLED_TOTAL}" -lt "${SAMPLE_MIN}" ]; then
        LOG_ERROR "镜像里 ELF 太少: 期望 >=${SAMPLE_MIN}, 实测 ${SAMPLED_TOTAL} 个 (候选 ${#candidates[@]} 个), 清单: $(tr '\n' ' ' <"${TEST_DIR}/elf.list" | head -c 500)"
        exit 1
    fi
}

# Full RELRO 的判据：程序头里同时存在 GNU_RELRO 段与 BIND_NOW 标志。
# 个别 binutils 不在 readelf -lW 的 FLAGS 列标注 BIND_NOW，此时再用
# 动态段的 FLAGS 复核一次，避免整机覆盖率被误算成 0%（那是假绿）。
function elf_full_relro() {
    local layout
    layout=$(timeout 20 readelf -lW "$1" 2>/dev/null) || return 1
    printf '%s\n' "${layout}" | grep -q 'GNU_RELRO' || return 1
    if printf '%s\n' "${layout}" | grep -q 'BIND_NOW'; then
        return 0
    fi
    timeout 20 readelf -dW "$1" 2>/dev/null | grep -q 'BIND_NOW'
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
    for tool in rpm file readelf awk; do
        command -v "${tool}" >/dev/null 2>&1 || { missing_tool="${tool}"; break; }
    done
    if [ -n "${missing_tool}" ]; then
        LOG_ERROR "前置校验失败: ${missing_tool} 缺失, 无法完成 ELF 抽样与加固属性判定 (期望 command -v ${missing_tool} 有输出, 实测为空; binutils 已尝试安装)"
        exit 1
    fi

    load_baseline relro
    RELRO_BASELINE="${BASELINE_VAL}"
    collect_elf_list
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    local elf relro_hit=0
    : >"${TEST_DIR}/relro-miss.txt"
    while IFS= read -r elf; do
        if elf_full_relro "${elf}"; then
            relro_hit=$((relro_hit + 1))
        else
            printf '%s\n' "${elf}" >>"${TEST_DIR}/relro-miss.txt"
        fi
    done <"${TEST_DIR}/elf.list"
    relro_pct=$(percent "${relro_hit}" "${SAMPLED_TOTAL}")
    relro_miss=$(wc -l <"${TEST_DIR}/relro-miss.txt")
    LOG_INFO "Full RELRO 覆盖率: ${relro_hit}/${SAMPLED_TOTAL} = ${relro_pct}%, 基线 ${RELRO_BASELINE}%"
    # 明细一次输出（前 20 条），日志调用数与样本量无关；完整清单在 relro-miss.txt。
    LOG_INFO "非 Full RELRO 抽样 ELF ${relro_miss} 个 (清单 ${TEST_DIR}/relro-miss.txt):"$'\n'"$(sed 's|^|  缺 GNU_RELRO/BIND_NOW: |' "${TEST_DIR}/relro-miss.txt" | head -n 20)"

    awk -v measured="${relro_pct}" -v baseline="${RELRO_BASELINE}" 'BEGIN { exit !(measured + 0 >= baseline + 0) }'
    CHECK_RESULT $? 0 0 "Full RELRO 覆盖率期望不低于基线 ${RELRO_BASELINE}%, 实测 ${relro_pct}% (${relro_hit}/${SAMPLED_TOTAL}), 非 Full RELRO 清单: $(tr '\n' ' ' <"${TEST_DIR}/relro-miss.txt" | head -c 500)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
