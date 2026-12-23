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
# @Desc      :   baseline-compliance 域私有 helper：定位 openRuyi datastream / profile、
#                跑一次 oscap xccdf eval、把 results XML 解析成可断言的计数。
#                文件名以 _lib.sh 结尾，不是用例；本文件不放 CHECK_RESULT。
#
# 边界（doc/os/安全测试设计.md §1.1）：本域**只**对发行版自带的 openRuyi profile
# 下结论。oscap 通过 ≠ CIS 达标，报告与失败消息里不得出现 "CIS 合规" 字样。
# #############################################

BC_CMD_T=120
BC_EVAL_T=540

# 前置：openscap + scap-security-guide 必须可用；缺失先装，装完仍缺才判红。
# 包不在仓也判红，失败消息带 `dnf list --available` 原文以区分"我们没装"与"发行版没有"。
function bc_require_tools() {
    if ! command -v oscap >/dev/null 2>&1; then
        local install_rc=0
        (DNF_INSTALL "openscap scap-security-guide") || install_rc=$?
        LOG_INFO "DNF_INSTALL \"openscap scap-security-guide\" rc=${install_rc}"
    fi
    if ! command -v oscap >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: oscap 不可用 (期望 openscap 包提供 /usr/bin/oscap, 实测 command -v oscap 为空); dnf list --available openscap 原文: $(timeout 120 dnf list --available openscap 2>&1 | tr '\n' ' ' | head -c 600)"
        exit 1
    fi
    if ! timeout 60 rpm -q --whatprovides /usr/bin/oscap >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: 没有包声明提供 /usr/bin/oscap (rpm -q --whatprovides rc 非 0); openscap 可能来自本地编译, 属环境不具备"
        exit 1
    fi
    LOG_INFO "oscap 版本: $(timeout 30 oscap --version 2>&1 | head -n 3 | tr '\n' ' ')"
}

# 定位 openRuyi datastream：路径从 `rpm -ql scap-security-guide` 取，不写死。
# 同时校验 datastream 声明了 openRuyi CPE——文件名对但内容被别人覆盖时仍然算错。
#
# 返回值走 stdout，因此本函数内所有 LOG_* 都重定向到 stderr：调用方是
# `DS=$(bc_resolve_ds ...)`，日志混进 stdout 会让 DS 变成多行文本（实测把
# profile 名污染成 "INFO ... std_openruyi:..."，oscap 直接报 profile 不认识）。
function bc_resolve_ds() {
    local out=$1
    local rc=0
    timeout "${BC_CMD_T}" rpm -ql scap-security-guide >"${out}/rpmlist.txt" 2>"${out}/rpmlist.err" || rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: rpm -ql scap-security-guide 失败 (期望 rc=0, 实测 rc=${rc}); dnf list --available scap-security-guide 原文: $(timeout 120 dnf list --available scap-security-guide 2>&1 | tr '\n' ' ' | head -c 600)" >&2
        exit 1
    fi
    local ds
    ds=$(grep -E 'ssg-openruyi-ds\.xml$' "${out}/rpmlist.txt" | head -n 1)
    if [ -z "${ds}" ]; then
        # 包升级可能改动产物名；退回到同目录里唯一的 openruyi datastream。
        local datadir
        datadir=$(dirname "$(grep -E '/xml/scap/ssg/content/[^/]+\.xml$' "${out}/rpmlist.txt" | head -n 1)")
        ds=$(find "${datadir}" -maxdepth 1 -name 'ssg-openruyi*ds*.xml' -type f 2>/dev/null | head -n 1)
        LOG_WARN "rpm -ql 里没有 ssg-openruyi-ds.xml, 退回目录搜索得到 '${ds}' (datadir=${datadir})" >&2
    fi
    if [ -z "${ds}" ] || [ ! -s "${ds}" ]; then
        LOG_ERROR "前置校验失败: 找不到 openRuyi datastream (期望 scap-security-guide 产出 ssg-openruyi-ds.xml, 实测 rpm -ql 清单里没有); 清单尾部: $(tail -n 10 "${out}/rpmlist.txt" | tr '\n' ' ' | head -c 500)" >&2
        exit 1
    fi
    if ! grep -q 'cpe:/o:openruyi:openruyi' "${ds}"; then
        LOG_ERROR "前置校验失败: ${ds} 未声明 openRuyi CPE (期望含 'cpe:/o:openruyi:openruyi'), 该 datastream 不是本产品的基线内容" >&2
        exit 1
    fi
    printf '%s\n' "${ds}"
    return 0
}

# 定位发行版自带的 profile：优先设计文档写明的 std_openruyi:all:l2_server；
# datastream 的 profile 标识若与文档不同（实测 26.11 上 oscap info 给出的是
# content_profile_standard），按 datastream 自己声明的那个唯一 profile 收口，
# 并把实际取值打进日志。绝不加载外部 profile 文件。
# 同 bc_resolve_ds：返回值走 stdout，日志一律 >&2。
function bc_resolve_profile() {
    local ds=$1 dir=$2
    local rc=0
    timeout "${BC_CMD_T}" oscap info --profiles "${ds}" >"${dir}/profiles.txt" 2>"${dir}/profiles.err" || rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: oscap info --profiles 失败 (期望 rc=0, 实测 rc=${rc}); stderr='$(tr '\n' ' ' <"${dir}/profiles.err" | head -c 500)'" >&2
        exit 1
    fi
    local line candidate=""
    for line in "std_openruyi:all:l2_server" "standard" "l2_server"; do
        if grep -qF "${line}" "${dir}/profiles.txt"; then
            candidate="${line}"
            break
        fi
    done
    if [ -z "${candidate}" ]; then
        # profile 标识不在预期口径内：判红而不是猜一个 id 去跑。猜错的 id 会让 oscap
        # 直接失败，或者更糟——跑到别的产品 profile 上去，结论就不再是"本发行版自带基线"。
        LOG_ERROR "前置校验失败: datastream 声明的 profile 不在预期口径内 (候选: std_openruyi:all:l2_server / standard / l2_server; oscap info --profiles 输出='$(tr '\n' ' ' <"${dir}/profiles.txt" | head -c 800)')" >&2
        exit 1
    fi
    LOG_INFO "oscap profile 列表: $(tr '\n' ' ' <"${dir}/profiles.txt" | head -c 600)" >&2
    LOG_INFO "本次评估使用的 profile: '${candidate}'" >&2
    printf '%s\n' "${candidate}"
    return 0
}

# 跑一次评估（只产出 results XML，不生成 HTML 报告：报告不影响任何断言）。
function bc_run_eval() {
    local ds=$1 profile=$2 results=$3 log=$4
    local rc=0
    timeout "${BC_EVAL_T}" oscap xccdf eval --profile "${profile}" \
        --results "${results}" "${ds}" >"${log}" 2>&1 || rc=$?
    return "${rc}"
}

# 把 results XML 的规则级结果抽成 "ruleid result" 每行一条。
# oscap 1.4.x 的属性名是全小写 idref（不是 idRef）；idref 与 <result> 不保证同一行，
# 按行状态机取"最近一次的 idref + 本行 result"。
function bc_extract_rule_results() {
    local xml=$1 out=$2
    awk '
        /<rule-result[[:space:]]/ {
            if (match($0, /idref="[^"]*"/)) {
                rule = substr($0, RSTART + 7, RLENGTH - 8)
            } else {
                rule = ""
            }
        }
        /<result>/ {
            state = $0
            sub(/.*<result>/, "", state)
            sub(/<\/result>.*/, "", state)
            gsub(/[[:space:]]/, "", state)
            if (state != "") print rule " " state
        }
    ' "${xml}" >"${out}"
    [ -s "${out}" ]
}

# 汇总：总数 / 四类结果计数 / family 数 / 每个 family 的计数 / 总分。
# family 口径：规则 id 去掉 `xccdf_org.<ns>.content_rule_` 前缀后的第一段
# （sysctl_* → sysctl、sshd_* → sshd、audit_rules_* → audit、auditd_* 归入 audit）。
function bc_summarize() {
    local rules=$1 out=$2
    awk '
        function fam_of(id, t) {
            t = id
            sub(/^.*content_rule_/, "", t)
            if (t == id) {
                sub(/^[A-Za-z0-9_.-]*content_rule_/, "", t)
            }
            sub(/_.*$/, "", t)
            if (t == "auditd") t = "audit"
            if (t == "") t = "unknown"
            return t
        }
        {
            id = $1
            st = $2
            total++
            # 抽不到 rule id（例如 oscap 改了属性名 idref -> idRef）时不能静默计入某
            # 个 family：那会让"解析链路断了"变成"规则数偏少但断言仍通过"。计入 unknown，
            # 由四类之和 != 总数暴露出来。
            if (id == "") { unk++; next }
            fam = fam_of(id)
            if (st == "pass") p[fam]++
            else if (st == "fail") f[fam]++
            else if (st == "notapplicable") na[fam]++
            else if (st == "error") err[fam]++
            else unk++
            if (!(fam in seen)) { seen[fam] = 1; nfam++ }
            if (st == "pass") tp++
            else if (st == "fail") tf++
            else if (st == "notapplicable") tna++
            else if (st == "error") terr++
        }
        END {
            printf "total=%d\n", total
            printf "pass=%d\n", tp
            printf "fail=%d\n", tf
            printf "notapplicable=%d\n", tna
            printf "error=%d\n", terr
            printf "unknown=%d\n", unk
            printf "families=%d\n", nfam
            for (x in seen) {
                printf "family=%s pass=%d fail=%d notapplicable=%d error=%d\n", x, p[x], f[x], na[x], err[x]
            }
        }
    ' "${rules}" | sort -V >"${out}"
    grep -q '^total=' "${out}"
}

# 从汇总文件取一个键的值（取不到时打印空）。
function bc_get() {
    local summary=$1 key=$2
    sed -n "s/^${key}=//p" "${summary}" | head -n 1
}

# 取某个 family 的 "pass fail notapplicable error" 四个计数。
function bc_family_counts() {
    local summary=$1 fam=$2
    local line
    line=$(sed -n "s/^family=${fam} //p" "${summary}" | head -n 1)
    if [ -z "${line}" ]; then
        printf '%s\n' "0 0 0 0"
        return 0
    fi
    printf '%s\n' "${line}" | sed -n 's/^pass=\([0-9]*\) fail=\([0-9]*\) notapplicable=\([0-9]*\) error=\([0-9]*\)$/\1 \2 \3 \4/p'
}

# 从 results XML 里取默认打分模型的分数（取不到时打印空）。
function bc_score() {
    local xml=$1
    sed -n 's/.*<score[^>]*>\([0-9.]*\)<\/score>.*/\1/p' "${xml}" | head -n 1
}

# 从基线文件取一个键的值。
function bc_baseline_get() {
    local file=$1 key=$2
    sed -n "s/^${key}=//p" "${file}" | head -n 1
}

# family 通过率（百分比整数，向下取整）：pass*100/(pass+fail)；分母为 0 时打印空。
function bc_pass_pct() {
    local pass=$1 fail=$2
    local denom=$((pass + fail))
    if [ "${denom}" -eq 0 ]; then
        return 0
    fi
    printf '%s\n' $((pass * 100 / denom))
}
