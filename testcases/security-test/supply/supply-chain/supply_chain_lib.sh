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
# @Desc      :   supply-chain 域私有 helper：dnf 生效配置读取 / 等距抽样 / rpm 校验分类。
#                不是用例脚本（文件名以 _lib.sh 结尾，check_suite_cases.py 的孤儿检查按
#                后缀排除）。本文件不放 CHECK_RESULT：判定只写在用例里，一例一条。
# #############################################

# 等距抽样：把总数切成不超过 want 段，取第 1、1+step、1+2*step… 项。
# 同一份 rpmdb 上永远得到同一份样本（下一轮可直接比对），不用随机源。
# 参数: $1=want $2=输入清单文件（调用方先 sort -u） $3=输出文件
# 注意必须吃文件而不是管道：先 wc -l 再 awk 会把同一个 stdin 读空。
function supply_sample_step() {
    local want=$1 infile=$2 outfile=$3 total step
    total=$(wc -l <"${infile}")
    step=$((total / want))
    [ "${step}" -lt 1 ] && step=1
    # 取第 1、1+step、1+2*step… 项。写成 (NR-1)%step==0 而不是 NR%step==1：
    # step=1 时后者恒假（NR%1 永远是 0），会把样本抽成空。
    awk -v step="${step}" -v want="${want}" '(NR - 1) % step == 0 && cnt < want { print; cnt++ }' \
        "${infile}" >"${outfile}"
    LOG_INFO "等距抽样: 总数 ${total}, step=${step}, want=${want}, 实取 $(wc -l <"${outfile}") 项"
}

# 前置：rpm 可用（供给链所有判定都基于 rpmdb）。
function supply_require_rpm() {
    if ! command -v rpm >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: rpm 命令不存在 (期望 rpm 可用, 实测 command -v rpm 为空)"
        exit 1
    fi
    if ! timeout 60 rpm -qa >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: rpm -qa 失败 (期望 rpmdb 可读, 实测 rc≠0): $(timeout 60 rpm -qa 2>&1 | head -c 300)"
        exit 1
    fi
}

# 取 dnf 的生效配置（含 main 与每个 repo 的最终取值），落到文件。
# 用 config-manager --dump 而不是 grep /etc/dnf/dnf.conf：只看生效值。
# 参数: $1=输出文件
function supply_dnf_dump() {
    local out=$1
    local rc=0
    if ! command -v dnf >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: dnf 命令不存在 (期望 dnf 可用, 实测 command -v dnf 为空)"
        exit 1
    fi
    timeout 120 dnf config-manager --dump >"${out}" 2>"${out}.err" || rc=$?
    if [ "${rc}" -ne 0 ] || [ ! -s "${out}" ]; then
        # dnf-plugins-core 提供 config-manager；缺失先装，装完仍不行才判前置红。
        local install_rc=0
        (DNF_INSTALL "dnf-plugins-core") || install_rc=$?
        LOG_WARN "dnf config-manager --dump rc=${rc}, 已尝试安装 dnf-plugins-core (rc=${install_rc})"
        rc=0
        timeout 120 dnf config-manager --dump >"${out}" 2>"${out}.err" || rc=$?
        if [ "${rc}" -ne 0 ] || [ ! -s "${out}" ]; then
            LOG_ERROR "前置校验失败: dnf config-manager --dump 失败 (期望 rc=0 且输出非空, 实测 rc=${rc}); stderr: $(tr '\n' ' ' <"${out}.err" | head -c 400); dnf list --available dnf-plugins-core 原文: $(timeout 120 dnf list --available dnf-plugins-core 2>&1 | tr '\n' ' ' | head -c 400)"
            exit 1
        fi
    fi
}

# 从 dump 文件里取某个 section 的某个键的生效值。
# 参数: $1=dump 文件 $2=section（如 main 或 repo id） $3=键名
function supply_dump_get() {
    local dump=$1 section=$2 key=$3
    awk -v sec="${section}" -v key="${key}" '
        /^[[:space:]]*\[/ {
            s = $0
            gsub(/^[[:space:]]*\[/, "", s)
            gsub(/\][[:space:]]*$/, "", s)
            inside = (s == sec)
            next
        }
        inside {
            line = $0
            gsub(/^[[:space:]]+/, "", line)
            if (line ~ "^" key "[[:space:]]*=") {
                sub("^" key "[[:space:]]*=[[:space:]]*", "", line)
                print line
                exit
            }
        }
    ' "${dump}"
}

# dump 里所有 section 名（按出现顺序）。
function supply_dump_sections() {
    awk '
        /^[[:space:]]*\[/ {
            s = $0
            gsub(/^[[:space:]]*\[/, "", s)
            gsub(/\][[:space:]]*$/, "", s)
            print s
        }
    ' "$1"
}

# 已启用的 repo id（dump 里 enabled 为真且不是 main）。
# 参数: $1=dump 文件
function supply_enabled_repos() {
    local dump=$1 section value
    for section in $(supply_dump_sections "${dump}"); do
        [ "${section}" = "main" ] && continue
        value=$(supply_dump_get "${dump}" "${section}" "enabled")
        case "${value}" in
        1 | true | True | TRUE | yes) printf '%s\n' "${section}" ;;
        esac
    done
}

# 等距抽样（对外入口）：$1=want $2=已排序的输入清单 $3=输出文件
function supply_sample_to_file() {
    local want=$1 infile=$2 out=$3
    supply_sample_step "${want}" "${infile}" "${out}"
}

# rpm -K 结论分类：打印 "digests" / "signatures" / "bad" / "error"。
# rpm -K 的通过行是 "digests signatures OK"；缺签名只有 "digests OK"。
function supply_rpm_k_class() {
    local out=$1
    if grep -qiE 'digests signatures OK|digests OK' "${out}" && ! grep -qiE 'BAD|NOT OK|MISSING KEYS|error' "${out}"; then
        if grep -qi 'digests signatures OK' "${out}"; then
            printf 'digests+signatures'
        else
            printf 'digests-only'
        fi
    elif grep -qiE 'BAD|NOT OK' "${out}"; then
        printf 'bad'
    else
        printf 'error'
    fi
}

# 生成 SBOM：优先 python3 -m sbom（python-python-sbom），其次 cargo-cyclonedx。
# 参数: $1=rpmm 文件 $2=输出 json
# 返回: 0=已产出非空 json；1=工具不可用（调用方据此判红并把 dnf list 原文带出来）
function supply_generate_sbom() {
    local rpmfile=$1 out=$2
    local rc=0
    if ! python3 -c 'import sbom' >/dev/null 2>&1; then
        local install_rc=0
        (DNF_INSTALL "python3-python-sbom") || install_rc=$?
        LOG_INFO "DNF_INSTALL python3-python-sbom rc=${install_rc}"
    fi
    if python3 -c 'import sbom' >/dev/null 2>&1; then
        # python-sbom 各版本参数名不完全一致（--path/--rpm），按 --help 的实际能力选。
        local help_out path_opt fmt_opt
        help_out=$(timeout 60 python3 -m sbom generate --help 2>&1)
        path_opt="--rpm"
        fmt_opt="json"
        printf '%s' "${help_out}" | grep -q -- '--path' && path_opt="--path"
        case "${help_out}" in
        *--format*) fmt_opt="--format json" ;;
        *--json*) fmt_opt="--json" ;;
        esac
        timeout 120 python3 -m sbom generate --format json "${path_opt}" "${rpmfile}" >"${out}" 2>"${out}.err" || rc=$?
        if [ "${rc}" -ne 0 ] || [ ! -s "${out}" ]; then
            # 再退一代：有的版本直接吃位置参数，或用 --format json 以外的写法。
            rc=0
            timeout 120 python3 -m sbom generate ${fmt_opt} "${path_opt}" "${rpmfile}" "${out}" >"${out}.log" 2>&1 || rc=$?
        fi
        if [ "${rc}" -eq 0 ] && [ -s "${out}" ]; then
            return 0
        fi
        LOG_WARN "python3 -m sbom 未产出 SBOM (rc=${rc}); --help 片段: $(printf '%s' "${help_out}" | head -c 300)"
    fi
    if command -v cargo-cyclonedx >/dev/null 2>&1 || command -v cargo >/dev/null 2>&1; then
        LOG_WARN "python-sbom 不可用, 尝试 cargo-cyclonedx（它只覆盖 Cargo 项目, 对 rpm 文件无输入接口）"
        LOG_INFO "cargo: $(command -v cargo-cyclonedx 2>/dev/null || command -v cargo 2>/dev/null)"
    fi
    return 1
}

# 把包名列表下载成 .rpm 到目录（dnf download 属于 dnf-plugins-core）。
# 参数: $1=目录 $2=包名清单文件 $3=日志
function supply_download_pkgs() {
    local dir=$1 list=$2 log=$3
    local rc=0
    mkdir -p "${dir}"
    if ! dnf download --help >/dev/null 2>&1; then
        local install_rc=0
        (DNF_INSTALL "dnf-plugins-core") || install_rc=$?
        LOG_INFO "DNF_INSTALL dnf-plugins-core rc=${install_rc}"
    fi
    timeout 240 dnf download --destdir "${dir}" $(cat "${list}") >"${log}" 2>&1 || rc=$?
    return ${rc}
}
