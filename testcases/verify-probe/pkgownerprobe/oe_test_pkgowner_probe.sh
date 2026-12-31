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
# @Desc   : pkgownerprobe —— check_meta 三条修法的真机只读取证探针。
#           1) owner map 的 rpm -qa queryformat 取证（Q1/Q2/Q3 行数、head-10、耗时、
#              Q1 按 pkgcheck is_file 同口径的普通文件/符号链接行数、去重路径数、去重包名数）。
#           2) A6 rich 依赖（python-scipy）：rpm -qR 原文与多条 libsolv 判定命令的 rc+原文。
#           3) A6 extras（python-ufo2ft）：rpm -qR 原文、fonttools 提供者、多条 whatprovides。
# #############################################
#
# 输出契约：读数一行 `DIAGPKGOWNER <key> <value>`（stdout）；每条命令的 rc 与原文
# 输出落在 `[pkgowner raw begin]` / `[pkgowner raw end]` 标记之间（stderr，进日志）。
# 取不到的读数落 UNAVAILABLE reason=...；单条命令失败不中断。
#
# 边界：只读系统。唯一写操作是 A6 取证需要的 `dnf -y install python-scipy python-ufo2ft`
# （仅当基线镜像未装；已装则记 already-in-baseline-image），post_test 卸掉探针装的包。
# 临时目录 /tmp/pkgownerprobe.* 由 post_test 删除。
#
# 判定：`CASE_RESULT 0 emitted=<N>`；N==0 时 `CASE_RESULT 1 emitted=0` 并 exit 1。
# 刻意不 source libs/locallibs/common_lib.sh（其 source 时会跑 python3 --version 并
# 可能触发 dnf install），就地补 LOG_* 与 main。

EXECUTE_T=30m

set -o pipefail

PROBE_MARK=DIAGPKGOWNER
PROBE_TMP=""
PROBE_OUT=""
PROBE_RC=0
PROBE_CMD=""
PROBE_REMOVE_LIST=""
T_RC=0
T_LINES=0
T_SECS=0
__DIAG_N=0

function LOG_INFO() { printf '[probe] %s\n' "$*" >&2; }
function LOG_WARN() { printf '[probe][warn] %s\n' "$*" >&2; }
function LOG_ERROR() { printf '[probe][error] %s\n' "$*" >&2; }

function probe_clean() {
    local val=$1
    local max=${2:-1200}
    local clean
    clean=$(printf '%s' "${val}" | tr '\r\n\t' ';;;' | tr -s ';' | cut -c1-"${max}")
    clean=${clean#;}
    clean=${clean%;}
    printf '%s' "${clean}"
}

function probe_emit() {
    local key=$1
    local val=$2
    local clean
    clean=$(probe_clean "${val}")
    [ -n "${clean}" ] || clean="UNAVAILABLE reason=empty-value"
    printf '%s %s %s\n' "${PROBE_MARK}" "${key}" "${clean}"
    __DIAG_N=$((__DIAG_N + 1))
}

function probe_fmt() {
    local rc=$1
    local out=$2
    if [ -z "${out}" ]; then
        printf 'rc=%s out=<empty>' "${rc}"
    else
        printf 'rc=%s out=%s' "${rc}" "${out}"
    fi
}

function probe_raw_block() {
    local label=$1
    local rc=$2
    local cmd=$3
    local meta=$4
    local body=$5
    LOG_INFO "===== [pkgowner raw begin] label=${label} rc=${rc} ${meta} cmd=${cmd} ====="
    if [ -n "${body}" ]; then
        printf '%s\n' "${body}" >&2
    else
        printf '<empty>\n' >&2
    fi
    LOG_INFO "===== [pkgowner raw end] label=${label} rc=${rc} ====="
}

# 在所有命令同一个 shell 层打开 pipefail，管道 rc 不被最后一段吞掉。
function probe_run() {
    local label=$1
    local cmd=$2
    PROBE_OUT=$(bash -o pipefail -c "${cmd}" 2>&1)
    PROBE_RC=$?
    PROBE_CMD=${cmd}
    probe_raw_block "${label}" "${PROBE_RC}" "${cmd}" "" "${PROBE_OUT}"
    return 0
}

# rpm -qa 三条 queryformat：单次执行计时、全量落临时文件统计行数，原文块只落 head-10。
function probe_timed_qf() {
    local label=$1
    local cmd=$2
    local out=$3
    local t0 t1 rc lines head10 err
    t0=$(date +%s.%N)
    bash -o pipefail -c "${cmd}" >"${out}" 2>"${out}.err"
    rc=$?
    t1=$(date +%s.%N)
    T_SECS=$(awk -v a="${t0}" -v b="${t1}" 'BEGIN { printf "%.2f", b - a }')
    T_LINES=$(wc -l <"${out}")
    T_RC=${rc}
    head10=$(head -n 10 "${out}")
    err=$(cat "${out}.err" 2>/dev/null)
    if [ -n "${err}" ]; then
        probe_raw_block "${label}.stderr" "${rc}" "${cmd}" "lines=${T_LINES} secs=${T_SECS}" "${err}"
    fi
    probe_raw_block "${label}.head10" "${rc}" "${cmd}" "lines=${T_LINES} secs=${T_SECS}" "${head10}"
    probe_emit "${label}.rc" "${rc}"
    probe_emit "${label}.lines" "${T_LINES}"
    probe_emit "${label}.secs" "${T_SECS}"
    return 0
}

function probe_group_owner_map() {
    local q1="${PROBE_TMP}/q1.out"
    local q2="${PROBE_TMP}/q2.out"
    local q3="${PROBE_TMP}/q3.out"
    local fl up un tot

    probe_run "A.pkgcount" "rpm -qa | wc -l"
    probe_emit "A.pkgcount" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    # Q1: FILENAMES / FILEMODES / NAME 逐文件三元组。
    probe_timed_qf "A.Q1" \
        "rpm -qa --qf '[%{FILENAMES}\t%{FILEMODES:octal}\t%{NAME}\n]'" "${q1}"
    # 与 pkgcheck_meta_is_file / pkgcheck_owner_map awk 同口径：
    # mode 去前导 0 后匹配 ^(10|12)[0-7][0-7][0-7][0-7]$；字段顺序 path/mode/name。
    read -r fl up un tot <<<"$(awk -F'\t' '
        function is_file(mode, m) {
            if (mode == "") return 0
            m = mode
            sub(/^0+/, "", m)
            return m ~ /^(10|12)[0-7][0-7][0-7][0-7]$/
        }
        {
            total++
            if ($1 != "" && $3 != "" && is_file($2)) {
                file_lines++
                paths[$1] = 1
                names[$3] = 1
            }
        }
        END {
            printf "%d %d %d %d\n", file_lines + 0, length(paths), length(names), total + 0
        }
    ' "${q1}")"
    probe_emit "A.Q1.stat_total_lines" "${tot}"
    probe_emit "A.Q1.file_lines" "${fl}"
    probe_emit "A.Q1.unique_paths" "${up}"
    probe_emit "A.Q1.unique_names" "${un}"

    # Q2: NAME 在括号外、FILENAMES/FILEMODES 在括号内。
    probe_timed_qf "A.Q2" \
        "rpm -qa --qf '%{NAME}\n[%{FILENAMES}\t%{FILEMODES:octal}\n]'" "${q2}"

    # Q3: 现行写法（NAME/FILEMODES/FILENAMES 全在括号内），对照验证 6 行假设。
    probe_timed_qf "A.Q3" \
        "rpm -qa --qf '[%{NAME}\t%{FILEMODES:octal}\t%{FILENAMES}\n]'" "${q3}"
}

function probe_group_install_a6() {
    local missing=""
    local scipy_state ufo2ft_state

    probe_run "A6.scipy_pre_rpm_q" "rpm -q python-scipy"
    local scipy_pre_rc=${PROBE_RC}
    probe_emit "A6.scipy_pre_rpm_q" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "A6.ufo2ft_pre_rpm_q" "rpm -q python-ufo2ft"
    local ufo2ft_pre_rc=${PROBE_RC}
    probe_emit "A6.ufo2ft_pre_rpm_q" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    if [ "${scipy_pre_rc}" -eq 0 ]; then
        scipy_state="already-in-baseline-image"
    else
        missing="${missing} python-scipy"
        scipy_state="missing-before-install"
    fi
    if [ "${ufo2ft_pre_rc}" -eq 0 ]; then
        ufo2ft_state="already-in-baseline-image"
    else
        missing="${missing} python-ufo2ft"
        ufo2ft_state="missing-before-install"
    fi

    if [ -n "${missing}" ]; then
        # 记录探针装过的目标；post_test 逐个确认已装后卸载。
        PROBE_REMOVE_LIST=$(printf '%s' "${missing}" | sed 's/^ *//')
        probe_run "A6.install" "dnf -y install${missing}"
        probe_emit "A6.install" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"
        if [ "${scipy_state}" = "missing-before-install" ]; then
            if rpm -q python-scipy >/dev/null 2>&1; then
                scipy_state="installed-by-probe"
            else
                scipy_state="install-failed"
            fi
        fi
        if [ "${ufo2ft_state}" = "missing-before-install" ]; then
            if rpm -q python-ufo2ft >/dev/null 2>&1; then
                ufo2ft_state="installed-by-probe"
            else
                ufo2ft_state="install-failed"
            fi
        fi
    else
        LOG_INFO "A6 packages: already-in-baseline-image (python-scipy, python-ufo2ft)"
        probe_emit "A6.install" "skipped reason=already-in-baseline-image"
    fi
    probe_emit "A6.scipy_state" "${scipy_state}"
    probe_emit "A6.ufo2ft_state" "${ufo2ft_state}"
}

function probe_group_rich_scipy() {
    probe_run "B.scipy_req_grep" \
        "rpm -qR python-scipy | grep -E ' with |^(python3.15dist\\()'"
    probe_emit "B.scipy_req_grep" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "B.dnf_whatprovides_rich" \
        "dnf repoquery --installed --whatprovides '(python3.15dist(numpy) < 2.8~~ with python3.15dist(numpy) >= 2)'"
    probe_emit "B.dnf_whatprovides_rich" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "B.dnf_whatprovides_plain_ge2" \
        "dnf repoquery --installed --whatprovides 'python3.15dist(numpy) >= 2'"
    probe_emit "B.dnf_whatprovides_plain_ge2" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "B.rpm_whatprovides_rich" \
        "rpm -q --whatprovides '(python3.15dist(numpy) < 2.8~~ with python3.15dist(numpy) >= 2)'"
    probe_emit "B.rpm_whatprovides_rich" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "B.dnf_requires_scipy" \
        "dnf repoquery --installed --requires python-scipy"
    probe_emit "B.dnf_requires_scipy" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "B.dnf_resolve_requires_scipy" \
        "dnf repoquery --installed --resolve --requires python-scipy"
    probe_emit "B.dnf_resolve_requires_scipy" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "B.dnf_whatprovides_numpy" \
        "dnf repoquery --installed --whatprovides 'python3.15dist(numpy)'"
    probe_emit "B.dnf_whatprovides_numpy" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"
}

function probe_group_extras_ufo2ft() {
    local pkg
    probe_run "C.ufo2ft_req_grep" \
        "rpm -qR python-ufo2ft | grep fonttools"
    probe_emit "C.ufo2ft_req_grep" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "C.fonttools_pkgs" "rpm -qa | grep -i fonttools"
    probe_emit "C.fonttools_pkgs" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"
    if [ "${PROBE_RC}" -eq 0 ] && [ -n "${PROBE_OUT}" ]; then
        while IFS= read -r pkg; do
            case "${pkg}" in
                "" | *[!A-Za-z0-9._+-]*) continue ;;
            esac
            probe_run "C.provides.${pkg}" "rpm -q --provides '${pkg}'"
            probe_emit "C.provides.${pkg}" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"
        done <<<"${PROBE_OUT}"
    fi

    probe_run "C.dnf_whatprovides_extras_ge" \
        "dnf repoquery --installed --whatprovides 'python3.15dist(fonttools[ufo]) >= 4.61.1'"
    probe_emit "C.dnf_whatprovides_extras_ge" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "C.dnf_whatprovides_plain_ge" \
        "dnf repoquery --installed --whatprovides 'python3.15dist(fonttools) >= 4.61.1'"
    probe_emit "C.dnf_whatprovides_plain_ge" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "C.dnf_whatprovides_extras_nover" \
        "dnf repoquery --installed --whatprovides 'python3.15dist(fonttools[ufo])'"
    probe_emit "C.dnf_whatprovides_extras_nover" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "C.dnf_whatprovides_plain_nover" \
        "dnf repoquery --installed --whatprovides 'python3.15dist(fonttools)'"
    probe_emit "C.dnf_whatprovides_plain_nover" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"

    probe_run "C.rpm_whatprovides_extras" \
        "rpm -q --whatprovides 'python3.15dist(fonttools[ufo])'"
    probe_emit "C.rpm_whatprovides_extras" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"
}

function pre_test() {
    LOG_INFO "Start pkgownerprobe preparation."
    PROBE_TMP=$(mktemp -d /tmp/pkgownerprobe.XXXXXX)
    LOG_INFO "probe tmp dir: ${PROBE_TMP}"
    LOG_INFO "End of pkgownerprobe preparation!"
    return 0
}

function run_test() {
    LOG_INFO "Start pkgownerprobe collection."
    probe_group_owner_map
    probe_group_install_a6
    probe_group_rich_scipy
    probe_group_extras_ufo2ft
    LOG_INFO "Finish pkgownerprobe collection."
    return 0
}

function post_test() {
    local pkg still=""
    LOG_INFO "Start environment cleanup."
    for pkg in ${PROBE_REMOVE_LIST}; do
        if rpm -q "${pkg}" >/dev/null 2>&1; then
            still="${still} ${pkg}"
        fi
    done
    if [ -n "${still}" ]; then
        still=$(printf '%s' "${still}" | sed 's/^ *//')
        probe_run "cleanup.dnf_remove" "dnf -y remove ${still}"
        probe_emit "A6.cleanup" "$(probe_fmt "${PROBE_RC}" "${PROBE_OUT}")"
    elif [ -n "${PROBE_REMOVE_LIST}" ]; then
        LOG_INFO "A6 cleanup: probe install targets are not installed (install failed)."
        probe_emit "A6.cleanup" "skipped reason=not-installed-after-probe"
    else
        LOG_INFO "A6 cleanup: nothing installed by probe."
        probe_emit "A6.cleanup" "skipped reason=nothing-installed-by-probe"
    fi
    if [ -n "${PROBE_TMP}" ] && [ -d "${PROBE_TMP}" ]; then
        rm -rf "${PROBE_TMP}"
    fi
    LOG_INFO "Finish environment cleanup!"
}

function main() {
    local rc=0
    pre_test
    run_test
    post_test
    if [ "${__DIAG_N}" -eq 0 ]; then
        printf 'CASE_RESULT 1 emitted=0 note=no-diagnostics-ran\n'
        rc=1
    else
        printf 'CASE_RESULT 0 emitted=%d\n' "${__DIAG_N}"
    fi
    LOG_INFO "${PROBE_MARK} emitted=${__DIAG_N} rc=${rc}"
    exit "${rc}"
}

main "$@"
