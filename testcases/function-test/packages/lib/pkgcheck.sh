#!/usr/bin/bash
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
#
# 包级检查实现。用例只调用这里的函数，不复制逻辑；用例数由包实际提供的东西决定：
#   install_pkg <pkg>              dnf install / rpm -V / dnf remove / 文件消失（每包 1 例）
#   check_meta <pkg>               元数据自洽（每包 1 例）
#   check_bin <pkg> <名> <路径>    /usr/bin、/usr/sbin、/usr/libexec 下的每个可执行文件各 1 例
#   check_unit <pkg> <unit> <路径>  .service/.socket/.timer/.path 每个 unit 各 1 例
#   check_conf <pkg> <路径>        /etc 下前 3 个文件各 1 例（mode/属主/属组与 rpm 元数据一致）
#   check_lib <pkg> <soname>...    有共享库时 1 例：ldconfig 能解析每个 soname，ldd 无 not found
#   check_mod <pkg> <py|perl> <模块>  语言模块 1 例：python3 -c 'import m' / perl -M m -e1
#
# 跳过约定：只有“环境前置不满足”才 exit 255，并在单独一行打 skip_reason=<原因>。
# 包缺失、文件缺失、命令非 0 一律走 CHECK_RESULT 判红。

PKGCHECK_ROOT=${PKGCHECK_ROOT:-/tmp/pkgcheck}
PKGCHECK_TIMEOUT=${PKGCHECK_TIMEOUT:-30}

function pkgcheck_workspace() {
    printf '%s/%s' "${PKGCHECK_ROOT}" "${PKG}"
}

# 环境前置不满足：原因独立一行（机器可读），随后 255 = mugen 的 skipped。
function pkgcheck_skip() {
    local reason=$1
    printf 'skip_reason=%s\n' "${reason}"
    LOG_WARN "skip: ${reason}"
    exit 255
}

function pkgcheck_init() {
    local ws
    ws=$(pkgcheck_workspace)
    rm -rf "${ws}"
    mkdir -p "${ws}"
}

# 失败时同时打出实测值与期望值；通过时不刷屏。CHECK_RESULT 负责计数与最终退出码。
function pkgcheck_assert() {
    local expect=$1
    local actual=$2
    local desc=$3
    if [ "${actual}" = "${expect}" ]; then
        return 0
    fi
    LOG_ERROR "FAIL ${desc}: 期望=${expect} 实测=${actual}"
    CHECK_RESULT "${actual}" "${expect}" 0 "FAIL ${desc}: 期望=${expect} 实测=${actual}"
}

# 与期望值无关的硬失败（文件缺失、unit 不可用、soname 解析不到……）：统一走这里，
# 避免每个调用点自己拼 CHECK_RESULT 的常量比较，也让失败消息只有一处格式。
function pkgcheck_fail() {
    local desc=$1
    LOG_ERROR "${desc}"
    CHECK_RESULT 1 0 0 "${desc}"
}

function pkgcheck_installed() {
    local pkg=$1
    rpm -q "${pkg}" >/dev/null 2>&1
}

# 保证包已安装：已装则直接用，未装则现装并在 post_test 里卸掉。
function pkgcheck_ensure_installed() {
    local pkg=$1
    local ws rc
    ws=$(pkgcheck_workspace)
    mkdir -p "${ws}"

    if pkgcheck_installed "${pkg}"; then
        LOG_INFO "${pkg} 已在基线镜像中，直接检查"
        return 0
    fi

    LOG_INFO "安装 ${pkg}（用例结束时卸掉）"
    dnf -y install "${pkg}" >"${ws}/ensure-install.log" 2>&1
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "dnf install ${pkg} 失败，实测 rc=${rc}，期望 rc=0"
        tail -n 40 "${ws}/ensure-install.log"
        if pkgcheck_installed "${pkg}"; then
            : >"${ws}/installed_by_us"
        fi
        CHECK_RESULT "${rc}" 0 0 "dnf install ${pkg} 失败：期望 rc=0 实测 rc=${rc}"
        return 1
    fi
    : >"${ws}/installed_by_us"
    LOG_INFO "dnf install ${pkg} 成功"
    return 0
}

# 用例 1：安装成功 -> rpm -V 干净 -> 卸载后包内文件消失。
function install_pkg() {
    local pkg=$1
    local ws rc out
    ws=$(pkgcheck_workspace)
    mkdir -p "${ws}"

    if pkgcheck_installed "${pkg}"; then
        pkgcheck_skip "package ${pkg} is already installed in the base image; install/remove delta cannot be observed"
    fi

    LOG_INFO "dnf install ${pkg}"
    dnf -y install "${pkg}" >"${ws}/install.log" 2>&1
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "dnf install ${pkg} 失败，实测 rc=${rc}，期望 rc=0"
        tail -n 40 "${ws}/install.log"
        if pkgcheck_installed "${pkg}"; then
            : >"${ws}/installed_by_us"
        fi
    fi
    pkgcheck_assert 0 "${rc}" "dnf install ${pkg} 返回码"
    if [ "${rc}" -ne 0 ]; then
        return 1
    fi

    rpm -q "${pkg}" >/dev/null 2>&1
    pkgcheck_assert 0 "$?" "dnf install 后 rpm -q ${pkg} 返回码"
    if [ ! -f "${ws}/installed_by_us" ] && pkgcheck_installed "${pkg}"; then
        : >"${ws}/installed_by_us"
    fi

    out=$(rpm -V "${pkg}" 2>&1)
    rc=$?
    pkgcheck_assert 0 "${rc}" "rpm -V ${pkg} 返回码"
    pkgcheck_assert "" "${out}" "rpm -V ${pkg} 输出（期望为空）"

    rpm -ql "${pkg}" >"${ws}/filelist" 2>/dev/null
    : >"${ws}/files_present"
    while IFS= read -r one_file; do
        [ -n "${one_file}" ] || continue
        [ -f "${one_file}" ] || continue
        printf '%s\n' "${one_file}" >>"${ws}/files_present"
    done <"${ws}/filelist"
    LOG_INFO "${pkg} 卸载前存在的包内普通文件 $(wc -l <"${ws}/files_present") 个"

    LOG_INFO "dnf remove ${pkg}"
    dnf -y remove "${pkg}" >"${ws}/remove.log" 2>&1
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "dnf remove ${pkg} 失败，实测 rc=${rc}，期望 rc=0"
        tail -n 40 "${ws}/remove.log"
    fi
    pkgcheck_assert 0 "${rc}" "dnf remove ${pkg} 返回码"

    rpm -q "${pkg}" >/dev/null 2>&1
    pkgcheck_assert 1 "$?" "dnf remove 后 rpm -q ${pkg} 返回码"

    while IFS= read -r one_file; do
        [ -n "${one_file}" ] || continue
        [ -e "${one_file}" ]
        pkgcheck_assert 1 "$?" "dnf remove 后文件应消失: ${one_file}"
    done <"${ws}/files_present"

    # 卸载成功：清掉“本用例装的”标记，post_test 不再重复卸载。
    rm -f "${ws}/installed_by_us"
    return 0
}

# rpm 的 :octal 形如 0100644：按类型位掩码只认普通文件（0100000）与符号链接（0120000）。
# 不能按 0100* 前缀直接比：带 setuid/setgid 的普通文件是 0104755/0102755，会漏掉。
# 目录（040755）、socket、FIFO、设备文件一律不进清单。
function pkgcheck_meta_is_file() {
    local mode=$1
    case "${mode}" in
        "" | *[!0-7]*) return 1 ;;
    esac
    local type_bits
    type_bits=$((0${mode} & 0170000))
    [ "${type_bits}" -eq $((0100000)) ] || [ "${type_bits}" -eq $((0120000)) ]
}

# task 级 路径→owner 集合 map：放在 PKGCHECK_ROOT 下而非 per-pkg workspace，
# pkgcheck_cleanup 只删 ${PKGCHECK_ROOT}/${PKG}，同任务多例/多包共享同一份缓存。
# 缺失、空文件或上次中断（只留 .tmp.*）都会在 pkgcheck_owner_map 里重建；
# 怀疑缓存陈旧时删掉该文件即可触发重建。
PKGCHECK_OWNER_MAP=${PKGCHECK_ROOT}/.pkg-owner-map
PKGCHECK_OWNER_MAP_PKGS=0
PKGCHECK_OWNER_MAP_PATHS=0
PKGCHECK_OWNER_MAP_RAW_LINES=0
PKGCHECK_OWNER_MAP_MIN_PKGS=100
PKGCHECK_OWNER_MAP_MIN_PATHS=1000

# 一次 rpm -qa 扫全库建 map。真机 rpm 6.0.1 实测：标量 NAME 与数组 FILEMODES/FILENAMES
# 同进一个 [...] 会报 "array iterator used with different sized arrays"，rc 仍为 0 但 stdout
# 只吐 9 行（仅单文件包），owner map 退化成 6–9 条。唯一可用格式 Q2 把 NAME 放在数组外：
#   包名单独一行（无 tab），随后该包若干 `路径<TAB>mode` 行。
# 只收普通文件(0100000)与符号链接(0120000)，与 pkgcheck_meta_is_file 同一类型位口径
# （awk 按 :octal 串去掉前导 0 后的类型前缀判 10/12，含 setuid/setgid 的 104755/102755
# 也算普通文件；目录 40755 不收）。
# 原始输出保留在 ${map}.raw（下次构建覆盖，不删），stderr 落 ${map}.raw.err；
# 先写 .tmp.$$ 再 mv 原子替换。rc!=0、0 条记录、或包数<100/路径数<1000 时删临时 map
# 返回 1，不留半截/退化的 map 缓存。
function pkgcheck_owner_map() {
    local map=${PKGCHECK_OWNER_MAP}
    local raw="${map}.raw"
    local raw_err="${map}.raw.err"
    local tmp rc lines raw_lines pkg_count path_count start end elapsed
    PKGCHECK_OWNER_MAP_PKGS=0
    PKGCHECK_OWNER_MAP_PATHS=0
    PKGCHECK_OWNER_MAP_RAW_LINES=0
    if [ -s "${map}" ]; then
        return 0
    fi
    mkdir -p "${PKGCHECK_ROOT}"
    tmp="${map}.tmp.$$"
    start=${SECONDS}
    rpm -qa --qf '%{NAME}\n[%{FILENAMES}\t%{FILEMODES:octal}\n]' >"${raw}" 2>"${raw_err}"
    rc=$?
    raw_lines=$(wc -l <"${raw}")
    PKGCHECK_OWNER_MAP_RAW_LINES=${raw_lines}
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "rpm -qa 构建 owner map 失败：期望 rc=0 实测 rc=${rc}，原始行数=${raw_lines}，stderr 尾: $(tail -n 5 "${raw_err}" | pkgcheck_oneline)"
        rm -f "${tmp}"
        return 1
    fi
    awk -F'\t' '
        function is_file(mode, m) {
            if (mode == "") return 0
            m = mode
            sub(/^0+/, "", m)
            return m ~ /^(10|12)[0-7][0-7][0-7][0-7]$/
        }
        NF < 2 {
            if ($0 != "") cur = $0
            next
        }
        {
            path = $1
            mode = $2
            if (cur == "" || path == "" || !is_file(mode)) next
            key = path SUBSEP cur
            if (key in seen) next
            seen[key] = 1
            if (path in own) own[path] = own[path] "," cur
            else own[path] = cur
        }
        END { for (p in own) print p "\t" own[p] }
    ' "${raw}" >"${tmp}"
    lines=$(wc -l <"${tmp}")
    path_count=${lines}
    pkg_count=$(awk -F'\t' '
        { n = split($2, a, ","); for (i = 1; i <= n; i++) if (a[i] != "") seen[a[i]] = 1 }
        END { print length(seen) }
    ' "${tmp}")
    PKGCHECK_OWNER_MAP_PKGS=${pkg_count}
    PKGCHECK_OWNER_MAP_PATHS=${path_count}
    if [ "${lines}" -eq 0 ]; then
        LOG_ERROR "rpm -qa 构建 owner map 为空：期望至少 1 条普通文件/符号链接记录 实测 0 条（原始行数=${raw_lines}，包数=${pkg_count}，路径数=${path_count}）"
        rm -f "${tmp}"
        return 1
    fi
    if [ "${pkg_count}" -lt "${PKGCHECK_OWNER_MAP_MIN_PKGS}" ] || [ "${path_count}" -lt "${PKGCHECK_OWNER_MAP_MIN_PATHS}" ]; then
        LOG_ERROR "owner map 过小：包数=${pkg_count}（下限 ${PKGCHECK_OWNER_MAP_MIN_PKGS}）路径数=${path_count}（下限 ${PKGCHECK_OWNER_MAP_MIN_PATHS}），疑似 rpm queryformat 退化（原始行数=${raw_lines}）"
        rm -f "${tmp}"
        return 1
    fi
    mv -f "${tmp}" "${map}"
    end=${SECONDS}
    elapsed=$((end - start))
    LOG_INFO "owner map 已构建：原始行数=${raw_lines} 包数=${pkg_count} 路径数=${path_count} 耗时=${elapsed}s 前3行=$(head -n 3 "${map}" | pkgcheck_oneline)（${map}）"
    return 0
}

# ---------- A6 依赖判定辅助：EVR 比较（lua 优先，awk 回退） ----------
# 真机证据（任务 274 pkgownerprobe）：extras capability（name[extras] >= evr）不能用
# dnf repoquery --whatprovides（rc=0 输出空），也不许把带版本串喂 rpm -q --whatprovides。
# 可判路径：rpm -q --whatprovides "<去版本约束的 cap 名>" 找 provider，再 rpm -q --provides
# 取该 cap 的 `= <evr>` 与需求约束比较。版本比较优先用镜像 rpm 自带 lua `rpm.vercmp`，
# 不可用时用下方 awk 实现的 RPM EVR 比较；两者都判不了就 UNAVAILABLE 红，不静默通过。
PKGCHECK_EVR_MODE=${PKGCHECK_EVR_MODE:-}
PKGCHECK_EVR_SELFTEST_DONE=${PKGCHECK_EVR_SELFTEST_DONE:-0}

function pkgcheck_evr_probe() {
    [ -z "${PKGCHECK_EVR_MODE}" ] || return 0
    local lua_out
    lua_out=$(rpm --eval '%{lua:print(rpm.vercmp("4.62.1","4.61.1"))}' 2>/dev/null | tr -d '[:space:]')
    case "${lua_out}" in
        -1 | 0 | 1) PKGCHECK_EVR_MODE=lua ;;
        *) PKGCHECK_EVR_MODE=awk ;;
    esac
}

function pkgcheck_evr_awk() {
    awk -v a="$1" -v b="$2" '
    function segcmp(x, y,   i, j, lx, ly, cx, cy, nx, ny) {
        lx = length(x); ly = length(y); i = 1; j = 1
        while (i <= lx || j <= ly) {
            cx = (i <= lx) ? substr(x, i, 1) : ""
            cy = (j <= ly) ? substr(y, j, 1) : ""
            if (cx == "~" || cy == "~") {
                if (cx == cy) { i++; j++; continue }
                return (cx == "~") ? -1 : 1
            }
            if (cx == "^" || cy == "^") {
                if (cx == "") return -1
                if (cy == "") return 1
                if (cx != "^") return 1
                if (cy != "^") return -1
                i++; j++; continue
            }
            if (cx ~ /[0-9]/ && cy ~ /[0-9]/) {
                nx = ""; while (i <= lx && substr(x, i, 1) ~ /[0-9]/) { nx = nx substr(x, i, 1); i++ }
                ny = ""; while (j <= ly && substr(y, j, 1) ~ /[0-9]/) { ny = ny substr(y, j, 1); j++ }
                sub(/^0+/, "", nx); sub(/^0+/, "", ny)
                if (length(nx) != length(ny)) return (length(nx) < length(ny)) ? -1 : 1
                if (nx != ny) return (nx < ny) ? -1 : 1
                continue
            }
            if (cx ~ /[A-Za-z]/ && cy ~ /[A-Za-z]/) {
                nx = ""; while (i <= lx && substr(x, i, 1) ~ /[A-Za-z]/) { nx = nx substr(x, i, 1); i++ }
                ny = ""; while (j <= ly && substr(y, j, 1) ~ /[A-Za-z]/) { ny = ny substr(y, j, 1); j++ }
                if (nx != ny) return (nx < ny) ? -1 : 1
                continue
            }
            if (cx == "") return (cy == "~" || cy == "^") ? 1 : -1
            if (cy == "") return (cx == "~" || cx == "^") ? -1 : 1
            if (cx !~ /[0-9A-Za-z~^]/) { i++; continue }
            if (cy !~ /[0-9A-Za-z~^]/) { j++; continue }
            return (cx < cy) ? -1 : 1
        }
        return 0
    }
    function evrsplit(s, arr) {
        # arr["epoch"], arr["ver"], arr["rel"]
        if (match(s, /^[0-9]+:/)) { arr["epoch"] = substr(s, 1, RLENGTH - 1); s = substr(s, RLENGTH + 1) }
        else arr["epoch"] = "0"
        if (match(s, /-[^-]+$/)) { arr["ver"] = substr(s, 1, RSTART - 1); arr["rel"] = substr(s, RSTART + 1) }
        else { arr["ver"] = s; arr["rel"] = "" }
    }
    BEGIN {
        evrsplit(a, A); evrsplit(b, B)
        ea = A["epoch"] + 0; eb = B["epoch"] + 0
        if (ea != eb) { print (ea < eb) ? -1 : 1; exit }
        r = segcmp(A["ver"], B["ver"])
        if (r == 0 && A["rel"] != "" && B["rel"] != "") r = segcmp(A["rel"], B["rel"])
        else if (r == 0 && A["rel"] != "" && B["rel"] == "") r = 1
        else if (r == 0 && A["rel"] == "" && B["rel"] != "") r = -1
        print r
    }' 2>/dev/null
    local rc=$?
    [ "${rc}" -eq 0 ]
}

function pkgcheck_evr_cmp() {
    local a=$1 b=$2 out
    case "${a}" in "" | *[!0-9A-Za-z:.~^_+=-]*) return 1 ;; esac
    case "${b}" in "" | *[!0-9A-Za-z:.~^_+=-]*) return 1 ;; esac
    pkgcheck_evr_probe
    if [ "${PKGCHECK_EVR_MODE}" = "lua" ]; then
        out=$(rpm --eval "%{lua:print(rpm.vercmp(\"${a}\",\"${b}\"))}" 2>/dev/null | tr -d '[:space:]')
        case "${out}" in
            -1 | 0 | 1) ;;
            *) PKGCHECK_EVR_MODE=awk ;;
        esac
    fi
    if [ "${PKGCHECK_EVR_MODE}" = "lua" ]; then
        printf '%s\n' "${out}"
        return 0
    fi
    out=$(pkgcheck_evr_awk "${a}" "${b}") || return 1
    case "${out}" in
        -1 | 0 | 1) printf '%s\n' "${out}"; return 0 ;;
    esac
    return 1
}

function pkgcheck_evr_constraint_ok() {
    local provided=$1 op=$2 required=$3 cmp
    pkgcheck_evr_probe
    if [ "${PKGCHECK_EVR_SELFTEST_DONE}" -eq 0 ]; then
        PKGCHECK_EVR_SELFTEST_DONE=1
        local r1 r2 s1="FAIL" s2="FAIL"
        r1=$(pkgcheck_evr_cmp 4.62.1 4.61.1) && { [ "${r1}" = "1" ] && s1="OK"; }
        r2=$(pkgcheck_evr_cmp 4.61.0 4.61.1) && { [ "${r2}" = "-1" ] && s2="OK"; }
        LOG_INFO "EVR 比较器自检 来源=${PKGCHECK_EVR_MODE} 4.62.1 vs 4.61.1=${r1:-ERR}(${s1}) 4.61.0 vs 4.61.1=${r2:-ERR}(${s2})"
    fi
    cmp=$(pkgcheck_evr_cmp "${provided}" "${required}") || return 2
    case "${op}" in
        "=") [ "${cmp}" -eq 0 ] && return 0 || return 1 ;;
        ">=") [ "${cmp}" -ge 0 ] && return 0 || return 1 ;;
        "<=") [ "${cmp}" -le 0 ] && return 0 || return 1 ;;
        ">") [ "${cmp}" -gt 0 ] && return 0 || return 1 ;;
        "<") [ "${cmp}" -lt 0 ] && return 0 || return 1 ;;
        *) return 2 ;;
    esac
}

# 元数据自洽：包已装 -> 文件清单可取 -> 普通文件/符号链接清单（0 条按目录型/元包判过）
# -> rpm -qR 的需求都有提供者 -> owner map 核对归属含本包 -> dnf repoquery --requires 可解。
# 每包 1 例，失败消息逐项给期望与实测。
function check_meta() {
    local pkg=$1
    local ws rc all_count count missing owner req unresolvable req_cap req_op req_evr req_providers req_provider req_provides req_prov_evr req_sat req_cmp_false req_unjudged rstat
    local one_file mode owners owners_sorted owner_match qf_done miss_count foreign_count shared
    local req_rc req_err
    local IFS_SAVED
    ws=$(pkgcheck_workspace)

    pkgcheck_ensure_installed "${pkg}" || return 1
    mkdir -p "${ws}"

    # 未安装时 rpm -ql 的 "package X is not installed" 打在 stdout，2> 挡不住；
    # 先证包已装，避免把这句话或半截输出当成文件清单。
    if ! rpm -q "${pkg}" >/dev/null 2>&1; then
        LOG_ERROR "UNAVAILABLE reason=not-installed: rpm -q ${pkg} 返回非 0，包未安装"
        pkgcheck_fail "UNAVAILABLE reason=not-installed: 包 ${pkg} 未安装，取不到文件清单"
        return 1
    fi

    # 清单同时取 mode：目录必须按 mode 排除。rpm 列目录不带尾斜杠，grep -v '/$' 一行也删不掉。
    rpm -q --qf '[%{FILENAMES}\t%{FILEMODES:octal}\n]' "${pkg}" >"${ws}/meta-all" 2>"${ws}/meta-files.err"
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "rpm -q --qf 取 ${pkg} 文件清单失败：期望 rc=0 实测 rc=${rc}，stderr: $(pkgcheck_oneline <"${ws}/meta-files.err")"
        CHECK_RESULT "${rc}" 0 0 "rpm -q --qf 取 ${pkg} 文件清单失败：期望 rc=0 实测 rc=${rc}"
        return 1
    fi
    # 空清单两读数判（不依赖 rpm -ql 文案）：rc=0 输出 0 行时，
    #   qf stderr 不含 error:/incorrect format 且标量探针 rpm -q --qf '%{NAME}' rc=0 非空
    #   = 包内无文件（元包），判通过记日志；其余一律 UNAVAILABLE 红，不 skip。
    # 输出有行但过滤后普通文件+符号链接 0 条 = 目录型/元包，判通过并记日志，不 skip。
    all_count=$(wc -l <"${ws}/meta-all")
    if [ "${all_count}" -eq 0 ]; then
        local qf_err scalar_rc scalar_out ql_rc ql_out
        qf_err=$(pkgcheck_oneline <"${ws}/meta-files.err")
        scalar_out=$(rpm -q --qf '%{NAME}\n' "${pkg}" 2>&1)
        scalar_rc=$?
        ql_out=$(rpm -ql "${pkg}" 2>&1)
        ql_rc=$?
        if [[ "${qf_err}" != *"error:"* && "${qf_err}" != *"incorrect format"* ]] \
            && [ "${scalar_rc}" -eq 0 ] && [ -n "${scalar_out//[[:space:]]/}" ]; then
            LOG_INFO "包内无文件（元包）：${pkg} rpm -qf 0 行、标量探针=${scalar_out}、rpm -ql=${ql_rc}/${ql_out}"
            return 0
        fi
        LOG_ERROR "rpm -q --qf 取 ${pkg} 文件清单输出为空：期望至少 1 行 实测 0 行；stderr: ${qf_err:-<空>}；标量探针 rc=${scalar_rc} out=${scalar_out:-<空>}；rpm -ql rc=${ql_rc} out=$(printf '%s' "${ql_out}" | head -n 3 | pkgcheck_oneline)"
        pkgcheck_fail "UNAVAILABLE reason=empty-query: rpm -q --qf 取 ${pkg} 文件清单输出 0 行（stderr=${qf_err:-<空>}；标量探针 rc=${scalar_rc}；rpm -ql rc=${ql_rc}）"
        return 1
    fi
    : >"${ws}/meta-files"
    while IFS=$'\t' read -r one_file mode; do
        [ -n "${one_file}" ] || continue
        if pkgcheck_meta_is_file "${mode}"; then
            printf '%s\n' "${one_file}" >>"${ws}/meta-files"
        fi
    done <"${ws}/meta-all"
    count=$(wc -l <"${ws}/meta-files")
    if [ "${count}" -eq 0 ]; then
        LOG_INFO "包内无普通文件（目录型/元包）：${pkg} 清单 ${all_count} 行均为目录/特殊文件，判通过"
        return 0
    fi
    LOG_INFO "${pkg} 文件清单 ${count} 条（普通文件/符号链接）"

    # rpmlib(...) 是 rpm 自身的内部能力，不参与 whatprovides 解析。
    rpm -qR "${pkg}" 2>"${ws}/meta-req.err" | grep -v '^rpmlib(' >"${ws}/meta-req"
    missing=""
    unresolvable=""
    while IFS= read -r req; do
        [ -n "${req}" ] || continue
        # 1) extras capability（cap 名含 [...]）+ 版本约束：274 实测 dnf repoquery --whatprovides
        #    对 [ufo] 类 capability rc=0 输出空（不可判），也不许把带版本串喂 rpm --whatprovides。
        #    走 rpm -q --whatprovides "<去版本约束 cap 名>" 找 provider，再 rpm -q --provides
        #    取该 cap 的提供版本与需求 EVR 比较；无版本 provide 视为满足（rpm/libsolv 语义）。
        if [[ "${req}" =~ ^[^[:space:]]+\[[^]]+\][^[:space:]]*[[:space:]](<=|>=|=|<|>)[[:space:]].+$ ]]; then
            req_cap=${req%%[[:space:]]*}
            req_op=$(printf '%s' "${req}" | sed -E 's/^[^[:space:]]+[[:space:]]+(<=|>=|=|<|>)[[:space:]].*/\1/')
            req_evr=${req#"${req_cap} ${req_op} "}
            req_providers=$(rpm -q --whatprovides "${req_cap}" 2>/dev/null)
            if [ -z "${req_providers}" ]; then
                missing="${missing}${missing:+ | }${req}"
                continue
            fi
            req_sat=0
            req_cmp_false=0
            req_unjudged=0
            while IFS= read -r req_provider; do
                [ -n "${req_provider}" ] || continue
                req_provides=$(rpm -q --provides "${req_provider}" 2>/dev/null) || { req_unjudged=1; continue; }
                if printf '%s\n' "${req_provides}" | awk -v c="${req_cap}" '$0 == c { found = 1 } END { exit(found ? 0 : 1) }'; then
                    req_sat=1
                    break
                fi
                req_prov_evr=$(printf '%s\n' "${req_provides}" | awk -v c="${req_cap}" '$1 == c && $2 == "=" { print $3; exit }')
                [ -n "${req_prov_evr}" ] || { req_unjudged=1; continue; }
                pkgcheck_evr_constraint_ok "${req_prov_evr}" "${req_op}" "${req_evr}"
                rstat=$?
                if [ "${rstat}" -eq 0 ]; then
                    req_sat=1
                    break
                elif [ "${rstat}" -eq 1 ]; then
                    req_cmp_false=1
                else
                    req_unjudged=1
                fi
            done <<< "${req_providers}"
            if [ "${req_sat}" -eq 1 ]; then
                continue
            fi
            if [ "${req_cmp_false}" -eq 1 ]; then
                missing="${missing}${missing:+ | }${req}"
            else
                unresolvable="${unresolvable}${unresolvable:+ | }${req}（provider=${req_providers//$'\n'/,} 取不到可比较的提供版本）"
            fi
            continue
        fi
        # 2) 其它含空白的需求（带版本 name op EVR、rich 依赖含 " with "）：整串交
        #    dnf repoquery --installed --whatprovides（274 实测 rich 串 rc=0 可判；libsolv 语义）。
        #    无空白 capability（soname 如 libc.so.6()(64bit)、裸 extras）不因含 '(' 误入此分支。
        if [[ "${req}" == *[[:space:]]* ]]; then
            dnf repoquery --installed --whatprovides "${req}" >"${ws}/meta-req-provider.out" 2>"${ws}/meta-req-provider.err"
            req_rc=$?
            if [ "${req_rc}" -ne 0 ]; then
                req_err=$(pkgcheck_oneline <"${ws}/meta-req-provider.err")
                LOG_ERROR "dnf repoquery --installed --whatprovides ${req} 失败：期望 rc=0 实测 rc=${req_rc}，stderr: ${req_err:-<空>}"
                unresolvable="${unresolvable}${unresolvable:+ | }${req}（dnf repoquery rc=${req_rc}）"
                continue
            fi
            if [ ! -s "${ws}/meta-req-provider.out" ]; then
                missing="${missing}${missing:+ | }${req}"
            fi
            continue
        fi
        # 3) 无空白普通 capability（soname / 文件路径 / 无版本名）：保持 rpm --whatprovides。
        if ! rpm -q --whatprovides "${req}" >/dev/null 2>&1; then
            missing="${missing}${missing:+ | }${req}"
        fi
    done <"${ws}/meta-req"
    if [ -n "${missing}" ]; then
        LOG_ERROR "rpm -qR ${pkg} 有未满足需求：${missing}"
        pkgcheck_fail "rpm -qR ${pkg} 有未满足需求：期望全部可解析 实测未满足 ${missing}"
        return 1
    fi
    if [ -n "${unresolvable}" ]; then
        LOG_ERROR "UNAVAILABLE reason=unmet-unresolvable:${pkg} 依赖判定不可解析：${unresolvable}"
        pkgcheck_fail "UNAVAILABLE reason=unmet-unresolvable: rpm -qR ${pkg} 有依赖无法判定是否满足（期望可解析）实测不可判定：${unresolvable}"
        return 1
    fi

    # 归属核对改为查 task 级 owner map（一次 rpm -qa 建的 路径→owner 集合），不再逐文件
    # rpm -qf。共享归属（如 iptables-legacy 的 /usr/bin/iptables 同属 iptables-nft）：
    # pkg ∈ owner 集合即通过，多 owner 记「共享归属 owners=a,b」；集合不含 pkg 才红。
    # qf-failed 口径：%post 删除的文件、%ghost 文件在 rpmdb 有清单记录但不在 owner map 的
    # 普通文件/符号链接里，这不是归属缺陷，但也不静默通过：统一按 UNAVAILABLE
    # reason=qf-failed 记红上报；map 缺失/为空时由 pkgcheck_owner_map 重新构建。
    if ! pkgcheck_owner_map; then
        LOG_ERROR "UNAVAILABLE reason=qf-failed:owner-map-unavailable file=*（${pkg}）包数=${PKGCHECK_OWNER_MAP_PKGS} 路径数=${PKGCHECK_OWNER_MAP_PATHS} 原始行数=${PKGCHECK_OWNER_MAP_RAW_LINES}"
        pkgcheck_fail "rpm -qa owner map 构建失败，${pkg} 的 ${count} 个文件归属不可解析（UNAVAILABLE reason=qf-failed；包数=${PKGCHECK_OWNER_MAP_PKGS} 路径数=${PKGCHECK_OWNER_MAP_PATHS} 原始行数=${PKGCHECK_OWNER_MAP_RAW_LINES}）"
        return 1
    fi
    awk -F'\t' 'NR == FNR { own[$1] = $2; next }
        { f = $1; if (f in own) print f "\t" own[f]; else print f "\t" }' \
        "${PKGCHECK_OWNER_MAP}" "${ws}/meta-files" >"${ws}/meta-owner-lookup"
    : >"${ws}/meta-owner-foreign"
    : >"${ws}/meta-owner-shared"
    : >"${ws}/meta-owner-miss"
    qf_done=0
    miss_count=0
    foreign_count=0
    while IFS=$'\t' read -r one_file owners; do
        [ -n "${one_file}" ] || continue
        qf_done=$((qf_done + 1))
        if [ $((qf_done % 200)) -eq 0 ]; then
            LOG_INFO "owner 核对进度 ${qf_done}/${count}（${pkg}）"
        fi
        if [ -z "${owners}" ]; then
            printf '%s\n' "${one_file}" >>"${ws}/meta-owner-miss"
            miss_count=$((miss_count + 1))
            if [ "${miss_count}" -le 10 ]; then
                LOG_ERROR "UNAVAILABLE reason=qf-failed:not-in-owner-map file=${one_file}"
            fi
            continue
        fi
        owner_match=0
        IFS_SAVED=${IFS}
        IFS=','
        for owner in ${owners}; do
            if [ "${owner}" = "${pkg}" ]; then
                owner_match=1
                break
            fi
        done
        IFS=${IFS_SAVED}
        if [ "${owner_match}" -eq 0 ]; then
            printf '%s\t%s\n' "${one_file}" "${owners}" >>"${ws}/meta-owner-foreign"
            foreign_count=$((foreign_count + 1))
            if [ "${foreign_count}" -le 10 ]; then
                LOG_ERROR "owner 核对归属异常样例：file=${one_file} owners=${owners}"
            fi
            continue
        fi
        case "${owners}" in
            *,*)
                owners_sorted=$(printf '%s\n' "${owners}" | tr ',' '\n' | LC_ALL=C sort -u | paste -sd, -)
                printf '%s\t%s\n' "${one_file}" "${owners_sorted}" >>"${ws}/meta-owner-shared"
                LOG_INFO "共享归属 owners=${owners_sorted} file=${one_file}"
                ;;
        esac
    done <"${ws}/meta-owner-lookup"

    if [ "${miss_count}" -gt 0 ]; then
        LOG_ERROR "owner 核对 ${pkg}：${miss_count}/${count} 个文件不在 owner map 中（UNAVAILABLE reason=qf-failed），明细见 ${ws}/meta-owner-miss（日志仅列前 10 条样例）"
    fi
    if [ "${foreign_count}" -gt 0 ]; then
        owner=$(cut -f2 "${ws}/meta-owner-foreign" | LC_ALL=C sort -u | pkgcheck_oneline)
        LOG_ERROR "owner 核对归属异常：期望 owner 集合含 ${pkg} 实测出现 owner=${owner}，明细见 ${ws}/meta-owner-foreign（${foreign_count} 个文件，日志仅列前 10 条样例）"
    fi
    if [ "${miss_count}" -gt 0 ]; then
        pkgcheck_fail "owner 核对 ${pkg}：${miss_count}/${count} 个文件归属不可解析（UNAVAILABLE reason=qf-failed）"
        return 1
    fi
    if [ "${foreign_count}" -gt 0 ]; then
        pkgcheck_fail "owner 核对归属异常：期望 owner 集合含 ${pkg} 实测出现 owner=${owner}"
        return 1
    fi
    shared=$(wc -l <"${ws}/meta-owner-shared")
    LOG_INFO "owner 核对 ${count} 个文件：owner 集合均含 ${pkg}（共享归属 ${shared} 个，外来 owner 0）"

    dnf repoquery --requires "${pkg}" >"${ws}/meta-repoquery.log" 2>&1
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "dnf repoquery --requires ${pkg} 失败：期望 rc=0 实测 rc=${rc}，尾部: $(tail -n 5 "${ws}/meta-repoquery.log" | pkgcheck_oneline)"
        CHECK_RESULT "${rc}" 0 0 "dnf repoquery --requires ${pkg} 失败：期望 rc=0 实测 rc=${rc}"
    fi
    return 0
}

# 守护进程名单：命中 /usr/sbin 且 basename 在这里的只跑 --help，绝不 start。
DAEMON_NAMES=("sshd" "chronyd" "crond" "atd" "rsyslogd" "auditd" "systemd-udevd"
              "nftables" "ip6tables" "iptables" "NetworkManager" "wpa_supplicant"
              "dhcpd" "named" "unbound" "dnsmasq" "smbd" "nmbd" "winbindd"
              "postfix" "master" "mariadbd" "mysqld" "redis-server" "rpcbind"
              "keepalived" "haproxy" "nginx" "httpd" "tuned" "irqbalance")

# 可执行文件：存在、可执行，然后按 10s 超时依次试 --version / --help / -h，
# 三支全失败才判红；rc 126/127/139 一律直接判红（不可执行/找不到/段错误）。
function check_bin() {
    local pkg=$1
    local base=$2
    local path=$3
    local ws resolved rc rc_version rc_help rc_h probe ok

    ws=$(pkgcheck_workspace)
    pkgcheck_ensure_installed "${pkg}" || return 1
    mkdir -p "${ws}"

    if [ ! -f "${path}" ]; then
        pkgcheck_fail "可执行文件不存在：${path}（期望 ${pkg} 装完后存在）"
        return 1
    fi
    if [ ! -x "${path}" ]; then
        pkgcheck_fail "可执行文件不可执行：${path} 实测 mode=$(stat -c %a "${path}" 2>/dev/null)，期望带执行位"
        return 1
    fi

    resolved=$(command -v "${base}" 2>/dev/null)
    if [ -z "${resolved}" ]; then
        # /usr/libexec 与部分 /usr/sbin 不在 PATH 里，这不动作缺陷：直接测声明的路径，
        # 但把“不在 PATH”写进日志，避免以后把它当成 command -v 命中的假象。
        LOG_INFO "command -v ${base} 未命中（${path} 不在 PATH 中），直接执行声明路径"
        resolved="${path}"
    fi

    local -a probes
    probes=("--version" "--help" "-h")
    case "$(dirname "${path}")/${base}" in
        /usr/sbin/*)
            for daemon in "${DAEMON_NAMES[@]}"; do
                if [ "${daemon}" = "${base}" ]; then
                    probes=("--help")
                    LOG_INFO "${base} 是守护进程，只跑 --help，不 start"
                    break
                fi
            done
            ;;
    esac

    rc_version=not-run
    rc_help=not-run
    rc_h=not-run
    ok=0
    for probe in "${probes[@]}"; do
        timeout 10 "${resolved}" "${probe}" </dev/null >"${ws}/bin-${base//\//_}.log" 2>&1
        rc=$?
        case "${probe}" in
            --version) rc_version=${rc} ;;
            --help) rc_help=${rc} ;;
            -h) rc_h=${rc} ;;
        esac
        # 一旦出现"跑不起来"的返回码就判红，不允许被另一个探针的 0 掩盖：
        # 124=超时挂死、126=不可执行、127=找不到、>=128=被信号终止（139=段错误）。
        case "${rc}" in
            124)
                LOG_ERROR "${path} ${probe} 超时 10s 未返回（124），判定为挂死，不再重试"
                CHECK_RESULT "${rc}" 0 0 "${path} ${probe} 超时 10s 未返回（124），判定为挂死"
                return 1
                ;;
            126 | 127)
                LOG_ERROR "${path} ${probe} 返回码 ${rc}（126=不可执行 127=找不到），不再重试"
                CHECK_RESULT "${rc}" 0 0 "${path} ${probe} 返回码 ${rc}（126=不可执行 127=找不到）"
                return 1
                ;;
            0)
                ok=1
                ;;
            *)
                if [ "${rc}" -ge 128 ]; then
                    LOG_ERROR "${path} ${probe} 被信号终止（rc=${rc}，139=段错误），不再重试"
                    CHECK_RESULT "${rc}" 0 0 "${path} ${probe} 被信号终止（rc=${rc}，139=段错误）"
                    return 1
                fi
                ;;
        esac
    done

    if [ "${ok}" -ne 0 ]; then
        LOG_INFO "${path} 可执行探测通过（--version=${rc_version} --help=${rc_help} -h=${rc_h}）"
        return 0
    fi
    LOG_ERROR "${path} 的 --version/--help/-h 全部失败：--version=${rc_version} --help=${rc_help} -h=${rc_h}，末行: $(tail -n 3 "${ws}/bin-${base//\//_}.log" | pkgcheck_oneline)"
    pkgcheck_fail "${path} 的 --version/--help/-h 全部失败：--version=${rc_version} --help=${rc_help} -h=${rc_h}"
    return 1
}

# 多行证据压成一行：既不丢行，也不把一条失败消息撑成多行日志。
function pkgcheck_oneline() {
    awk '{ printf "%s%s", sep, $0; sep=" | " }'
}

# unit 启动失败的证据：journalctl 末 20 行（由 -n 20 截断，不在本地再截一次）。
function pkgcheck_unit_journal() {
    local unit=$1 out
    if ! command -v journalctl >/dev/null 2>&1; then
        printf 'journalctl 不可用'
        return 0
    fi
    out=$(journalctl -u "${unit}" -n 20 --no-pager 2>&1)
    if [ -z "${out}" ]; then
        printf 'journalctl 无输出'
        return 0
    fi
    printf '%s\n' "${out}" | pkgcheck_oneline
}

# systemd unit：文件存在 -> systemctl cat rc=0 -> 三态判定：
#   LoadState != loaded      -> unit 本身不可用（not-found / bad-setting / masked），判红；
#   ConditionResult = no     -> 环境条件未满足，打印原因后不启动，不判红；
#   其余                     -> start 并断言 rc=0 且 is-active=active，失败带 journal 末 20 行。
function check_unit() {
    local pkg=$1
    local unit=$2
    local path=$3
    local ws rc load_state load_err load_rc cond cond_rc start_rc active journal

    ws=$(pkgcheck_workspace)
    pkgcheck_ensure_installed "${pkg}" || return 1
    mkdir -p "${ws}"

    if [ ! -f "${path}" ]; then
        pkgcheck_fail "systemd unit 文件不存在：${path}（期望 ${pkg} 装完后存在）"
        return 1
    fi

    if ! command -v systemctl >/dev/null 2>&1; then
        pkgcheck_skip "package ${pkg} ships systemd units but systemctl is not available in this environment"
    fi

    systemctl cat "${unit}" >"${ws}/unit-cat.log" 2>&1
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "systemctl cat ${unit} 失败：期望 rc=0 实测 rc=${rc}，stderr: $(head -n 3 "${ws}/unit-cat.log" | pkgcheck_oneline)"
        CHECK_RESULT "${rc}" 0 0 "systemctl cat ${unit} 失败：期望 rc=0 实测 rc=${rc}"
        return 1
    fi

    load_state=$(systemctl show -p LoadState --value "${unit}" 2>"${ws}/unit-loadstate.err")
    load_rc=$?
    load_err=$(pkgcheck_oneline <"${ws}/unit-loadstate.err")
    pkgcheck_assert 0 "${load_rc}" "systemctl show -p LoadState ${unit} 返回码（stderr: ${load_err:-<空>}）"
    pkgcheck_assert loaded "${load_state}" "systemd unit ${unit} LoadState（${path}；stderr: ${load_err:-<空>}）"
    if [ "${load_rc}" -ne 0 ] || [ "${load_state}" != "loaded" ]; then
        return 1
    fi

    if systemctl is-active --quiet "${unit}"; then
        LOG_INFO "unit ${unit} 已 active，本次不启动"
        return 0
    fi

    cond=$(systemctl show -p ConditionResult --value "${unit}" 2>"${ws}/unit-condition.err")
    cond_rc=$?
    pkgcheck_assert 0 "${cond_rc}" "systemctl show -p ConditionResult ${unit} 返回码"
    if [ "${cond}" = "no" ]; then
        LOG_INFO "unit ${unit} 条件未满足（ConditionResult=no），本次不启动"
        return 0
    fi

    printf '%s\n' "${unit}" >>"${ws}/units_started"
    systemctl start "${unit}" >"${ws}/unit-start.log" 2>&1
    start_rc=$?
    active=$(systemctl is-active "${unit}" 2>/dev/null)
    journal=""
    if [ "${start_rc}" -ne 0 ] || [ "${active}" != "active" ]; then
        journal=$(pkgcheck_unit_journal "${unit}")
    fi
    pkgcheck_assert 0 "${start_rc}" "systemctl start ${unit} 返回码（journal 末 20 行: ${journal:-<空>}）"
    pkgcheck_assert active "${active}" "systemctl is-active ${unit} 输出（journal 末 20 行: ${journal:-<空>}）"
    return 0
}

# 配置文件：路径存在、可读、非空，mode/属主/属组与 rpm -ql --dump 的记录一致。
# 不做「必须是 644」这类自造期望：基线只有包自己声明的元数据。
function check_conf() {
    local pkg=$1
    local path=$2
    local ws rc dump mode dump_owner dump_group uid gid uname gname size
    ws=$(pkgcheck_workspace)

    pkgcheck_ensure_installed "${pkg}" || return 1
    mkdir -p "${ws}"

    rpm -ql --dump "${pkg}" >"${ws}/conf-dump" 2>"${ws}/conf-dump.err"
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "rpm -ql --dump ${pkg} 失败：期望 rc=0 实测 rc=${rc}，stderr: $(pkgcheck_oneline <"${ws}/conf-dump.err")"
        CHECK_RESULT "${rc}" 0 0 "rpm -ql --dump ${pkg} 失败：期望 rc=0 实测 rc=${rc}"
        return 1
    fi

    dump=$(awk -v p="${path}" '$1 == p { print; exit }' "${ws}/conf-dump")
    if [ -z "${dump}" ]; then
        pkgcheck_fail "rpm -ql --dump 里没有这个文件：${path}（期望 ${pkg} 的元数据声明它）"
        return 1
    fi
    size=$(printf '%s\n' "${dump}" | awk '{ print $2 }')
    mode=$(printf '%s\n' "${dump}" | awk '{ print $5 }')
    dump_owner=$(printf '%s\n' "${dump}" | awk '{ print $6 }')
    dump_group=$(printf '%s\n' "${dump}" | awk '{ print $7 }')

    if [ ! -e "${path}" ]; then
        pkgcheck_fail "配置文件不存在：${path}（期望 ${pkg} 装完后存在）"
        return 1
    fi
    if [ ! -r "${path}" ]; then
        pkgcheck_fail "配置文件不可读：${path} 实测 mode=$(stat -c %a "${path}" 2>/dev/null)"
        return 1
    fi
    if [ -f "${path}" ] && [ ! -s "${path}" ]; then
        LOG_ERROR "配置文件为空：${path} 实测 size=0，期望 size>0"
        CHECK_RESULT "$(stat -c %s "${path}" 2>/dev/null)" 1 0 "配置文件为空：${path} 实测 size=$(stat -c %s "${path}" 2>/dev/null) 期望 size>0"
        return 1
    fi
    LOG_INFO "${path} 存在可读，rpm 元数据 size=${size} mode=${mode} owner=${dump_owner} group=${dump_group}"

    local actual_mode
    actual_mode=$(printf '%o' $(( 0${mode} & 07777 )))
    if [ "$(stat -c %a "${path}" 2>/dev/null)" != "${actual_mode}" ]; then
        LOG_ERROR "配置文件 mode 与 rpm 元数据不一致：${path} 期望=${actual_mode} 实测=$(stat -c %a "${path}" 2>/dev/null)"
        CHECK_RESULT "$(stat -c %a "${path}" 2>/dev/null)" "${actual_mode}" 0 "配置文件 mode 与 rpm 元数据不一致：${path} 期望=${actual_mode} 实测=$(stat -c %a "${path}" 2>/dev/null)"
    fi

    read -r uid gid uname gname < <(stat -c '%u %g %U %G' "${path}" 2>/dev/null)
    if [ "${dump_owner}" != "${uid}" ] && [ "${dump_owner}" != "${uname}" ]; then
        LOG_ERROR "配置文件属主与 rpm 元数据不一致：${path} 期望=${dump_owner} 实测 uid=${uid} name=${uname}"
        CHECK_RESULT "${uid}" "${dump_owner}" 0 "配置文件属主与 rpm 元数据不一致：${path} 期望=${dump_owner} 实测 uid=${uid} name=${uname}"
    fi
    if [ "${dump_group}" != "${gid}" ] && [ "${dump_group}" != "${gname}" ]; then
        LOG_ERROR "配置文件属组与 rpm 元数据不一致：${path} 期望=${dump_group} 实测 gid=${gid} name=${gname}"
        CHECK_RESULT "${gid}" "${dump_group}" 0 "配置文件属组与 rpm 元数据不一致：${path} 期望=${dump_group} 实测 gid=${gid} name=${gname}"
    fi
    return 0
}

# 共享库：每个 soname 必须被 ldconfig -p 解析到；该 soname 对应文件的 ldd 输出里
# 不允许出现 "not found"。
function check_lib() {
    local pkg=$1
    shift
    local ws rc soname libpath notfound
    ws=$(pkgcheck_workspace)

    pkgcheck_ensure_installed "${pkg}" || return 1
    mkdir -p "${ws}"

    ldconfig -p >"${ws}/ldconfig.out" 2>"${ws}/ldconfig.err"
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "ldconfig -p 失败：期望 rc=0 实测 rc=${rc}，stderr: $(pkgcheck_oneline <"${ws}/ldconfig.err")"
        CHECK_RESULT "${rc}" 0 0 "ldconfig -p 失败：期望 rc=0 实测 rc=${rc}"
        return 1
    fi

    rpm -ql "${pkg}" >"${ws}/lib-files" 2>/dev/null
    for soname in "$@"; do
        if ! awk -v want="${soname}" '$1 == want { found = 1 } END { exit !found }' "${ws}/ldconfig.out"; then
            pkgcheck_fail "soname 未被 ldconfig 解析：${soname}（期望 ${pkg} 的库能被 ldconfig -p 列到）"
            continue
        fi
        libpath=$(grep -E "/${soname//./\\.}\$" "${ws}/lib-files" | head -n 1)
        if [ -z "${libpath}" ]; then
            libpath=$(grep -F "/${soname}" "${ws}/lib-files" | grep '\.so' | head -n 1)
        fi
        if [ -z "${libpath}" ] || [ ! -e "${libpath}" ]; then
            pkgcheck_fail "soname 对应文件不存在：${soname}（${pkg} 的 rpm -ql 里找不到，实测路径=${libpath:-<空>}）"
            continue
        fi
        ldd "${libpath}" >"${ws}/ldd.log" 2>&1
        notfound=$(grep 'not found' "${ws}/ldd.log" | pkgcheck_oneline)
        if [ -n "${notfound}" ]; then
            LOG_ERROR "ldd ${libpath} 存在未解析依赖：${notfound}"
            pkgcheck_fail "ldd ${libpath} 存在未解析依赖：期望空 实测 ${notfound}"
        fi
    done
    return 0
}

# 语言模块：python 用 python3 -c 'import <mod>'，perl 用 perl -M<mod> -e1。两者都只看 rc。
function check_mod() {
    local pkg=$1
    local lang=$2
    local module=$3
    local ws rc err
    ws=$(pkgcheck_workspace)

    pkgcheck_ensure_installed "${pkg}" || return 1
    mkdir -p "${ws}"

    case "${lang}" in
        python)
            if ! command -v python3 >/dev/null 2>&1; then
                pkgcheck_fail "python3 不可用，无法导入 ${module}（期望 ${pkg} 的依赖提供 python3）"
                return 1
            fi
            python3 -c "import ${module}" >"${ws}/mod.log" 2>&1
            rc=$?
            if [ "${rc}" -ne 0 ]; then
                err=$(tail -n 3 "${ws}/mod.log" | pkgcheck_oneline)
                LOG_ERROR "python3 导入 ${module} 失败：期望 rc=0 实测 rc=${rc}，stderr: ${err}"
                CHECK_RESULT "${rc}" 0 0 "python3 导入 ${module} 失败：期望 rc=0 实测 rc=${rc}"
                return 1
            fi
            ;;
        perl)
            if ! command -v perl >/dev/null 2>&1; then
                pkgcheck_fail "perl 不可用，无法加载 ${module}（期望 ${pkg} 的依赖提供 perl）"
                return 1
            fi
            perl -M"${module}" -e1 >"${ws}/mod.log" 2>&1
            rc=$?
            if [ "${rc}" -ne 0 ]; then
                err=$(tail -n 3 "${ws}/mod.log" | pkgcheck_oneline)
                LOG_ERROR "perl 加载 ${module} 失败：期望 rc=0 实测 rc=${rc}，stderr: ${err}"
                CHECK_RESULT "${rc}" 0 0 "perl 加载 ${module} 失败：期望 rc=0 实测 rc=${rc}"
                return 1
            fi
            ;;
        *)
            LOG_ERROR "未知语言模块类型：${lang}（期望 python 或 perl）"
            CHECK_RESULT "${lang}" python 0 "未知语言模块类型：${lang}（期望 python 或 perl）"
            return 1
            ;;
    esac
    LOG_INFO "语言模块 ${module} 加载通过（${lang}）"
    return 0
}

# post_test 统一清理：停掉本用例启动的 unit，卸掉本用例装的包。
function pkgcheck_cleanup() {
    local ws
    ws=$(pkgcheck_workspace)
    [ -d "${ws}" ] || return 0

    if [ -s "${ws}/units_started" ]; then
        while IFS= read -r unit; do
            [ -n "${unit}" ] || continue
            systemctl stop "${unit}" >/dev/null 2>&1 ||
                LOG_WARN "systemctl stop ${unit} 失败，请手工确认服务状态"
        done <"${ws}/units_started"
    fi

    if [ -f "${ws}/installed_by_us" ]; then
        dnf -y remove "${PKG}" >"${ws}/cleanup-remove.log" 2>&1 ||
            LOG_WARN "dnf remove ${PKG} 失败，请手工确认已卸载: $(tail -n 5 "${ws}/cleanup-remove.log")"
    fi

    rm -rf "${ws}"
    return 0
}
