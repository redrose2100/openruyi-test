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

# dnf 配置根。生产为空（真实 /）；本地桩测试可指向临时目录，模拟
# /etc/dnf/dnf.conf 与 /etc/yum.repos.d/*.repo。
SUPPLY_DNF_ROOT="${SUPPLY_DNF_ROOT:-}"

# 收集 dnf 生效配置来源：/etc/dnf/dnf.conf、默认 reposdir、reposdir= 指向的目录、
# include= 链。db 里没有插件时 dnf5 不支持 config-manager --dump，所以这里只读文件。
# 参数: $1=输出清单文件（每行一个绝对路径）
function supply__collect_config_files() {
    local out=$1 root="${SUPPLY_DNF_ROOT}"
    local work="${out}.work" before="${out}.before" f d tok p line key value g
    : >"${work}"
    [ -f "${root}/etc/dnf/dnf.conf" ] && printf '%s\n' "${root}/etc/dnf/dnf.conf" >>"${work}"
    for d in /etc/yum.repos.d /etc/dnf/repos.d /etc/yum/repos.d /etc/distro.repos.d; do
        for f in "${root}${d}"/*.repo; do
            [ -f "${f}" ] && printf '%s\n' "${f}" >>"${work}"
        done
    done
    local round=0
    # include/reposdir 可能再引入文件；跑有限轮次直到集合稳定（上限 8 防环）。
    while [ "${round}" -lt 8 ]; do
        round=$((round + 1))
        cp -f "${work}" "${before}" 2>/dev/null || : >"${before}"
        while IFS= read -r f; do
            [ -f "${f}" ] || continue
            while IFS= read -r line; do
                key=$(printf '%s' "${line%%=*}" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
                value=${line#*=}
                value=$(printf '%s' "${value}" | tr ',' ' ')
                for tok in ${value}; do
                    tok=$(printf '%s' "${tok}" | tr -d "\"\047")
                    [ -n "${tok}" ] || continue
                    case "${tok}" in
                        /*) p="${root}${tok}" ;;
                        *) p="$(dirname "${f}")/${tok}" ;;
                    esac
                    if [ "${key}" = "reposdir" ]; then
                        for g in "${p}"/*.repo; do
                            [ -f "${g}" ] && printf '%s\n' "${g}" >>"${work}"
                        done
                    else
                        for g in ${p}; do
                            [ -f "${g}" ] && printf '%s\n' "${g}" >>"${work}"
                        done
                    fi
                done
            done < <(timeout 10 sed -e 's/#.*$//' "${f}" 2>/dev/null |
                grep -iE '^[[:space:]]*(include|reposdir)[[:space:]]*=')
        done <"${before}"
        sort -u "${work}" -o "${work}"
        cmp -s "${work}" "${before}" && break
    done
    cp -f "${work}" "${out}"
}

# 取 dnf 的生效配置（含 main 与每个 repo 的最终取值），落到文件。
# 输出格式与旧 config-manager --dump 一致：`[section]` 后跟 `key = value`，
# 因此 supply_dump_get / supply_dump_sections 的调用面不变。
# 生效语义：enabled/gpgcheck/repo_gpgcheck/sslverify/localpkg_gpgcheck/
# installonly_limit/installonlypkgs/protected_packages 缺省时补 dnf 默认值。
# 参数: $1=输出文件
function supply_dnf_dump() {
    local out=$1
    local files="${out}.sources" merged="${out}.merged"
    local f
    supply__collect_config_files "${files}"
    if [ ! -s "${files}" ]; then
        LOG_WARN "SUPPLY_DNF_SOURCE=unavailable: 未找到 /etc/dnf/dnf.conf 或 *.repo (root='${SUPPLY_DNF_ROOT:-/}')"
        : >"${out}"
        return 0
    fi
    : >"${merged}"
    while IFS= read -r f; do
        [ -f "${f}" ] || continue
        printf '# source %s\n' "${f}" >>"${merged}"
        timeout 10 cat "${f}" >>"${merged}" 2>/dev/null
        printf '\n' >>"${merged}"
    done <"${files}"

    timeout 60 awk '
        BEGIN {
            cur = "main"; n = 0; sect_seen["main"] = 1; order[++n] = "main"
            cnt = split("baseurl gpgkey includepkgs excludepkgs exclude installonlypkgs", rp, " ")
            for (ri = 1; ri <= cnt; ri++) repeatable[rp[ri]] = 1
        }
        function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
        function note_key(sec, k) {
            if (!((sec, k) in key_seen)) { key_seen[sec, k] = 1; korder[sec] = korder[sec] " " k }
        }
        {
            line = $0
            sub(/\r$/, "", line)
            sub(/#.*/, "", line)
            line = trim(line)
            if (line == "") next
            if (line ~ /^\[.*\]$/) {
                sec = line
                gsub(/^\[/, "", sec)
                gsub(/\][ \t]*$/, "", sec)
                sec = trim(sec)
                if (!(sec in sect_seen)) { sect_seen[sec] = 1; order[++n] = sec }
                cur = sec
                lastkey = ""
                next
            }
            eq = index(line, "=")
            if (eq == 0) {
                # 纯续行：只对可重复键生效（baseurl 多行写法）。
                if (lastkey != "" && (lastkey in repeatable)) {
                    vals[cur, lastkey] = vals[cur, lastkey] ", " line
                }
                next
            }
            key = tolower(trim(substr(line, 1, eq - 1)))
            gsub(/[ \t]/, "", key)
            val = trim(substr(line, eq + 1))
            gsub(/^"|"$/, "", val)
            if (key == "") next
            # include= / reposdir= 是文件收集指令，不是仓库生效配置，不写进 dump。
            if (key == "include" || key == "reposdir") next
            note_key(cur, key)
            if (key in repeatable && ((cur, key) in vals) && vals[cur, key] != "")
                vals[cur, key] = vals[cur, key] ", " val
            else
                vals[cur, key] = val
            lastkey = key
        }
        END {
            # dnf 缺省值（只补"生效值"确实存在的键，格式与 dump 一致）。
            # 补默认值时同步登记键序，否则注入了值却不会被打印。
            if (vals["main", "gpgcheck"] == "") { vals["main", "gpgcheck"] = "1"; note_key("main", "gpgcheck") }
            if (vals["main", "localpkg_gpgcheck"] == "") { vals["main", "localpkg_gpgcheck"] = "0"; note_key("main", "localpkg_gpgcheck") }
            if (vals["main", "installonly_limit"] == "") { vals["main", "installonly_limit"] = "3"; note_key("main", "installonly_limit") }
            if (vals["main", "installonlypkgs"] == "") {
                vals["main", "installonlypkgs"] = "kernel kernel-core kernel-modules kernel-modules-extra"
                note_key("main", "installonlypkgs")
            }
            if (vals["main", "protected_packages"] == "") { vals["main", "protected_packages"] = "dnf"; note_key("main", "protected_packages") }
            for (i = 1; i <= n; i++) {
                sec = order[i]
                if (sec == "main") continue
                if (vals[sec, "enabled"] == "") { vals[sec, "enabled"] = "1"; note_key(sec, "enabled") }
                if (vals[sec, "gpgcheck"] == "") {
                    vals[sec, "gpgcheck"] = (vals["main", "gpgcheck"] != "" ? vals["main", "gpgcheck"] : "1")
                    note_key(sec, "gpgcheck")
                }
                if (vals[sec, "repo_gpgcheck"] == "") { vals[sec, "repo_gpgcheck"] = "0"; note_key(sec, "repo_gpgcheck") }
                if (vals[sec, "sslverify"] == "") { vals[sec, "sslverify"] = "1"; note_key(sec, "sslverify") }
            }
            # main 必须最先输出（getter 按出现顺序查找）。
            print "[main]"
            cnt = split(korder["main"], mk, " ")
            for (j = 1; j <= cnt; j++) print mk[j] " = " vals["main", mk[j]]
            for (i = 1; i <= n; i++) {
                sec = order[i]
                if (sec == "main") continue
                print "[" sec "]"
                cnt = split(korder[sec], rk, " ")
                for (j = 1; j <= cnt; j++) print rk[j] " = " vals[sec, rk[j]]
            }
        }
    ' "${merged}" >"${out}" 2>"${out}.awk.err"
    if [ "${?}" -ne 0 ] || [ ! -s "${out}" ]; then
        LOG_ERROR "SUPPLY_DNF_PARSE_FAILED: awk 解析 dnf 配置失败; stderr: $(tr '\n' ' ' <"${out}.awk.err" 2>/dev/null | head -c 300)"
        : >"${out}"
        return 0
    fi
    LOG_INFO "SUPPLY_DNF_SOURCE=files count=$(grep -c . "${files}"): $(tr '\n' ' ' <"${files}" | head -c 500)"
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
        # dnf 的 enabled 缺省就是 1；旧 dump 可能不写该键，按"未禁用"处理。
        case "${value}" in
        "" | 1 | true | True | TRUE | yes) printf '%s\n' "${section}" ;;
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
# 参数: $1=目录 $2=包名清单文件 $3=日志 [$4..]=透传给 dnf download 的附加参数
function supply_download_pkgs() {
    local dir=$1 list=$2 log=$3
    shift 3
    local rc=0
    mkdir -p "${dir}"
    if ! dnf download --help >/dev/null 2>&1; then
        local install_rc=0
        (DNF_INSTALL "dnf-plugins-core") || install_rc=$?
        LOG_INFO "DNF_INSTALL dnf-plugins-core rc=${install_rc}"
    fi
    timeout 240 dnf download "$@" --destdir "${dir}" $(cat "${list}") >"${log}" 2>&1 || rc=$?
    return ${rc}
}
