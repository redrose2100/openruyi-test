#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   Security test: the live file-capability inventory is a subset of the committed baseline; any capability outside it fails
# @TC        :   TC-SEC-BH-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=240
TEST_DIR="/tmp/security_binary_hardening_09_caps_baseline"
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BASELINE_DIR="${SCRIPT_DIR}/baseline"

# 断言口径（采数与运行必须完全一致，改一侧必须改另一侧）：
#   * 数据源: `getcap -r / 2>/dev/null` 全量，不抽样、不按包过滤；
#   * 归一化: 每条 "path cap_a,cap_b" —— capabilities 按 C 序排序、逗号连接，
#     整份清单按路径排序去重（getcap 的输出顺序与空格数在版本间不稳定，
#     不归一化的直接 diff 会产生假红/假绿）；
#   * 断言指向: 实际 ⊆ 基线（不是"在基线里能查到某个值"）。逐路径按
#     <name>=<flags> 比集合：
#       实际有、基线无路径                         ⇒ 红（新加了 capability）
#       同路径同 cap 但 flags 多出字母（ep→eip）   ⇒ 红（继承/生效集变大）
#       基线有、实际无（少 cap / 少 flag / 整条没）⇒ 不红（镜像少装包不是缺陷）
#       基线缺失 / 格式不可解析 / entries 不符     ⇒ 红（fail-closed，防误删基线）

function normalize_caps() {
    local src=$1 dst=$2 line path caps
    : >"${dst}"
    while IFS= read -r line; do
        case "${line}" in
            "" | "#"*) continue ;;
        esac
        path=${line%% *}
        caps=${line#* }
        # 只有路径没有 capabilities 的行不构成一条记录
        [ "${path}" = "${line}" ] && continue
        caps=$(printf '%s' "${caps}" | tr ',' ' ' | tr -s ' ' '\n' | LC_ALL=C sort -u | paste -sd, -)
        [ -z "${caps}" ] && continue
        printf '%s %s\n' "${path}" "${caps}" >>"${dst}"
    done <"${src}"
    if [ -s "${dst}" ]; then
        LC_ALL=C sort -u "${dst}" -o "${dst}"
    fi
}

# caps_delta <baseline> <current> <new-out> <reduced-out>
# 逐路径做 capabilities 集合差。capability 是 <name>=<flags>，其中 flags 是
# e(ffective)/i(nheritable)/p(ermitted) 的字母集合，两种情况要分开判：
#   * name 不在基线里                        → 新增（提权面变大，红）
#   * name 在基线里但 flags 多出字母（eip）  → 新增（提权面变大，红）
# 少了字母、少了 name、整条路径消失都只写入 reduced-out（收紧不是问题）。
# 只看整串 "cap_x=ep" 是否逐字相等是不够的：那样 "ep"→"p" 这种收紧会被误判红，
# 而 "ep"→"eip" 这种增权只在逐字比较时才恰好命中，语义不可靠。
function caps_delta() {
    : >"$3"
    : >"$4"
    awk -v new_out="$3" -v reduced_out="$4" '
        FNR == NR {
            base[$1] = $2
            order[++nb] = $1
            next
        }
        {
            seen[$1] = 1
            if (!($1 in base)) {
                printf "%s 未在基线中 (caps=%s)\n", $1, $2 > new_out
                next
            }
            m = split(base[$1], b, ",")
            for (i = 1; i <= m; i++) {
                split(b[i], kv, "=")
                bflags[kv[1]] = kv[2]
            }
            n = split($2, c, ",")
            extra = ""
            gone = ""
            for (i = 1; i <= n; i++) {
                split(c[i], cv, "=")
                cname = cv[1]
                cflags = cv[2]
                got[cname] = 1
                if (!(cname in bflags)) {
                    extra = extra (extra == "" ? "" : ", ") "+" c[i]
                    continue
                }
                addflags = ""
                L = length(cflags)
                for (j = 1; j <= L; j++) {
                    ch = substr(cflags, j, 1)
                    if (index(bflags[cname], ch) == 0) addflags = addflags ch
                }
                if (addflags != "") extra = extra (extra == "" ? "" : ", ") "+" cname "=" addflags
                dropflags = ""
                BL = length(bflags[cname])
                for (j = 1; j <= BL; j++) {
                    ch = substr(bflags[cname], j, 1)
                    if (index(cflags, ch) == 0) dropflags = dropflags ch
                }
                if (dropflags != "") gone = gone (gone == "" ? "" : ", ") "-" cname "=" dropflags
            }
            for (i = 1; i <= m; i++) {
                split(b[i], kv, "=")
                if (!(kv[1] in got)) gone = gone (gone == "" ? "" : ", ") "-" kv[1]
            }
            if (extra != "") {
                printf "%s 新增 capabilities: %s (基线 %s)\n", $1, extra, base[$1] > new_out
            }
            if (gone != "") {
                printf "%s 减少 capabilities: %s (基线 %s)\n", $1, gone, base[$1] > reduced_out
            }
            delete bflags
            delete got
        }
        END {
            for (i = 1; i <= nb; i++) {
                if (!(order[i] in seen)) {
                    printf "%s 已不再带 capabilities (基线 %s)\n", order[i], base[order[i]] > reduced_out
                }
            }
        }
    ' "$1" "$2"
}

function resolve_getcap() {
    local candidate
    for candidate in "$(command -v getcap 2>/dev/null)" /usr/sbin/getcap /sbin/getcap /usr/bin/getcap; do
        test -n "${candidate}" && test -x "${candidate}" && {
            printf '%s\n' "${candidate}"
            return 0
        }
    done
    return 1
}

# 采数入口（只打印、不断言）。mugen 用 `bash <本文件>` 无参数调用，不会进入这里。
# 只在 verify/caps-collect-* 分支的采集任务里跑，标准输出原样就是基线文件内容：
#   bash test_binary_hardening_09_caps_baseline.sh --collect > baseline/caps-<ID-VERSION_ID>.txt
function collect_baseline() {
    local getcap_bin tmp image provider
    getcap_bin=$(resolve_getcap) || {
        printf 'getcap 不可用: 期望 getcap 由 libcap 提供 (rpm -q --whatprovides /usr/sbin/getcap), 实测未找到\n' >&2
        return 1
    }
    tmp=$(mktemp -d)
    timeout 120 "${getcap_bin}" -r / 2>"${tmp}/err" >"${tmp}/raw"
    normalize_caps "${tmp}/raw" "${tmp}/norm"
    image=$(. /etc/os-release 2>/dev/null && printf '%s' "${PRETTY_NAME:-unknown}")
    # 首行是基线头：image= 与 kernel= 必须都有，否则换镜像后分不清"产品变了"
    # 还是"镜像换了"。entries= 是条目数自校验（load_baseline 会核对）。
    printf '# image="%s" kernel=%s date=%s command="getcap -r / 2>/dev/null" entries=%s\n' \
        "${image}" "$(uname -r)" "$(date -Iseconds)" "$(wc -l <"${tmp}/norm")"
    # 提供 getcap 的包一并记录：换包后条目可能不变而来源变了，没有这行分不清
    # 是产品变更还是打包方式变更。按采集任务要求用 `|| true`，无输出也要留痕。
    provider=$(rpm -q --whatprovides /usr/sbin/getcap 2>&1) || true
    printf '# getcap_provider: rpm -q --whatprovides /usr/sbin/getcap -> %s\n' "${provider:-<无输出>}"
    printf '# getcap_path: %s\n' "${getcap_bin}"
    if [ -s "${tmp}/err" ]; then
        printf '# getcap_stderr_head: %s\n' "$(tr '\n' ' ' <"${tmp}/err" | head -c 300)"
    fi
    cat "${tmp}/norm"
    rm -rf "${tmp}"
}

# 离线自证（不碰真机）：喂 fixture 文件证明"基线外条目必须判红"这个判据真的会红，
# 同时证明"收紧"不会被误判成红。用法：bash <本文件> --caps-selftest
function caps_selftest() {
    local tmp failures=0
    tmp=$(mktemp -d)
    printf '%s\n' '/usr/bin/fixture_a cap_net_raw=ep' >"${tmp}/base.txt"

    # 1) 与基线完全一致 → 必须绿（无新增）
    printf '%s\n' '/usr/bin/fixture_a cap_net_raw=ep' >"${tmp}/same.txt"
    caps_delta "${tmp}/base.txt" "${tmp}/same.txt" "${tmp}/new1" "${tmp}/red1"
    if [ -s "${tmp}/new1" ]; then
        printf 'FAIL 用例1(一致应绿): %s\n' "$(tr '\n' ' ' <"${tmp}/new1")"
        failures=$((failures + 1))
    else
        printf 'PASS 用例1(一致应绿): 新增 0 条\n'
    fi

    # 2) 基线外路径（新增一个带 caps 的二进制）→ 必须红
    printf '%s\n%s\n' '/usr/bin/fixture_a cap_net_raw=ep' '/usr/bin/fixture_b cap_sys_admin=ep' >"${tmp}/newpath.txt"
    caps_delta "${tmp}/base.txt" "${tmp}/newpath.txt" "${tmp}/new2" "${tmp}/red2"
    if grep -q 'fixture_b' "${tmp}/new2" && [ ! -s "${tmp}/red2" ]; then
        printf 'PASS 用例2(基线外路径应红): %s\n' "$(tr '\n' ' ' <"${tmp}/new2")"
    else
        printf 'FAIL 用例2(基线外路径应红): new=(%s) reduced=(%s)\n' "$(tr '\n' ' ' <"${tmp}/new2")" "$(tr '\n' ' ' <"${tmp}/red2")"
        failures=$((failures + 1))
    fi

    # 3) 同一路径多一个 capability（提权面变大）→ 必须红
    printf '%s\n' '/usr/bin/fixture_a cap_net_admin=ep,cap_net_raw=ep' >"${tmp}/grow.txt"
    caps_delta "${tmp}/base.txt" "${tmp}/grow.txt" "${tmp}/new3" "${tmp}/red3"
    if grep -q 'cap_net_admin' "${tmp}/new3"; then
        printf 'PASS 用例3(同路径增权应红): %s\n' "$(tr '\n' ' ' <"${tmp}/new3")"
    else
        printf 'FAIL 用例3(同路径增权应红): new=(%s)\n' "$(tr '\n' ' ' <"${tmp}/new3")"
        failures=$((failures + 1))
    fi

    # 4) 同一路径少一个 flag（收紧）→ 必须绿，且进 reduced 记录
    printf '%s\n' '/usr/bin/fixture_a cap_net_raw=p' >"${tmp}/shrink.txt"
    caps_delta "${tmp}/base.txt" "${tmp}/shrink.txt" "${tmp}/new4" "${tmp}/red4"
    if [ ! -s "${tmp}/new4" ] && grep -q 'fixture_a' "${tmp}/red4"; then
        printf 'PASS 用例4(收紧应绿且记录): %s\n' "$(tr '\n' ' ' <"${tmp}/red4")"
    else
        printf 'FAIL 用例4(收紧应绿且记录): new=(%s) reduced=(%s)\n' "$(tr '\n' ' ' <"${tmp}/new4")" "$(tr '\n' ' ' <"${tmp}/red4")"
        failures=$((failures + 1))
    fi

    # 5) 同一路径同一 capability 多一个 flag（ep -> eip，继承集变大）→ 必须红
    printf '%s\n' '/usr/bin/fixture_a cap_net_raw=eip' >"${tmp}/flags.txt"
    caps_delta "${tmp}/base.txt" "${tmp}/flags.txt" "${tmp}/new5" "${tmp}/red5"
    if grep -q 'cap_net_raw=i' "${tmp}/new5"; then
        printf 'PASS 用例5(同 cap 增 flag 应红): %s\n' "$(tr '\n' ' ' <"${tmp}/new5")"
    else
        printf 'FAIL 用例5(同 cap 增 flag 应红): new=(%s)\n' "$(tr '\n' ' ' <"${tmp}/new5")"
        failures=$((failures + 1))
    fi

    rm -rf "${tmp}"
    if [ "${failures}" -ne 0 ]; then
        printf '自测失败: %s 项与预期不符\n' "${failures}"
        return 1
    fi
    printf '自测通过: 5/5\n'
    return 0
}

# 运行时解析"当前仓库 revision"，用于判断基线是否过期。顺序：
# EXT_RPM_URL -> EXIST_RPM_URLS 首个 -> /etc/yum.repos.d/*.repo 的 baseurl。
# 取不到就返回非 0，由调用方判红：拿不到当前 revision 就无法判断基线是否该重生成，
# 这时放过等于用旧标准断言新产品，是最隐蔽的一类假绿。
function resolve_repo_url() {
    local candidate
    candidate="${EXT_RPM_URL:-}"
    [ -n "${candidate}" ] && { printf '%s\n' "${candidate%% *}"; return 0; }
    candidate="${EXIST_RPM_URLS:-}"
    [ -n "${candidate}" ] && { printf '%s\n' "${candidate%% *}"; return 0; }
    candidate=$(grep -rhE '^[[:space:]]*baseurl[[:space:]]*=' /etc/yum.repos.d/*.repo 2>/dev/null \
        | head -n 1 | sed -E 's/^[[:space:]]*baseurl[[:space:]]*=[[:space:]]*//')
    [ -n "${candidate}" ] && { printf '%s\n' "${candidate%% *}"; return 0; }
    return 1
}

function fetch_repo_revision() {
    local url="$1" body=""
    if command -v curl >/dev/null 2>&1; then
        body=$(curl -sfL --max-time 30 "${url%/}/repodata/repomd.xml" 2>/dev/null)
    elif command -v wget >/dev/null 2>&1; then
        body=$(wget -q -T 30 -O - "${url%/}/repodata/repomd.xml" 2>/dev/null)
    elif command -v python3 >/dev/null 2>&1; then
        body=$(python3 -c 'import sys,urllib.request; sys.stdout.write(urllib.request.urlopen(sys.argv[1].rstrip("/")+"/repodata/repomd.xml", timeout=30).read().decode())' "${url}" 2>/dev/null)
    fi
    printf '%s\n' "${body}" | sed -n 's:.*<revision>\([0-9][0-9]*\)</revision>.*:\1:p' | head -n 1
}

function load_baseline() {
    local distro_id declared actual source="" cur_rev="" repo_url="" baseline_rev="" other
    if [ ! -f /etc/os-release ]; then
        LOG_ERROR "前置校验失败: /etc/os-release 不存在, 无法确定基线文件名 (期望存在且含 ID/VERSION_ID)"
        exit 1
    fi
    . /etc/os-release
    if [ -z "${ID}" ] || [ -z "${VERSION_ID}" ]; then
        LOG_ERROR "前置校验失败: /etc/os-release 缺 ID 或 VERSION_ID, 无法确定基线文件名 (期望形如 caps-openruyi-26.11.txt)"
        exit 1
    fi
    distro_id="${ID}-${VERSION_ID}"

    # 基线的主来源是仓库 RPM 的 FILECAPS，所以先按当前仓库 revision 找；
    # 镜像采数版（caps-<ID-VERSION>.txt）只在没有仓库版时回落使用。
    repo_url=$(resolve_repo_url) || repo_url=""
    cur_rev=""
    [ -n "${repo_url}" ] && cur_rev=$(fetch_repo_revision "${repo_url}")
    if [ -z "${cur_rev}" ]; then
        LOG_ERROR "前置校验失败: 无法确定当前仓库 revision (期望 EXT_RPM_URL / EXIST_RPM_URLS / yum.repos.d baseurl 任一能取到 repomd.xml 的 <revision>, 实测试过 url='${repo_url}'): 基线是否过期无法判断, fail-closed"
        exit 1
    fi

    if [ -f "${BASELINE_DIR}/caps-${cur_rev}.txt" ]; then
        BASELINE_FILE="${BASELINE_DIR}/caps-${cur_rev}.txt"
    else
        # 目录里存在仓库版基线、但当前 revision 不是它：不允许回落到另一种来源。
        # 这种情况文件在、格式对、entries 也对，只有 revision 是旧的，是最容易静默放过的一种。
        other=$(grep -l 'repo_revision=' "${BASELINE_DIR}"/caps-*.txt 2>/dev/null | head -n 1)
        if [ -n "${other}" ]; then
            baseline_rev=$(grep -oE 'repo_revision=[0-9]+' "${other}" | tail -n 1 | sed 's/repo_revision=//')
            LOG_ERROR "baseline stale: repo_revision=${baseline_rev:-unknown}, current=${cur_rev}, regenerate with gen_caps_baseline.py (期望 ${BASELINE_DIR}/caps-${cur_rev}.txt, 实测只有 $(basename -- "${other}"))"
            exit 1
        fi
        BASELINE_FILE="${BASELINE_DIR}/caps-${distro_id}.txt"
        if [ ! -f "${BASELINE_FILE}" ]; then
            LOG_ERROR "缺少基线文件 ${BASELINE_FILE}: 期望用 baseline/gen_caps_baseline.py 按当前仓库生成 caps-${cur_rev}.txt 后入库, 实测该文件不存在 (fail-closed, 不做跨仓库回落)"
            exit 1
        fi
    fi

    # 锚点二选一：仓库版认 repo_revision=，机器采数版认 image= + kernel= 齐全。
    # 都没有就分不清"产品变了"与"换仓库/换镜像了"，判红。
    baseline_rev=$(grep -oE 'repo_revision=[0-9]+' "${BASELINE_FILE}" | tail -n 1 | sed 's/repo_revision=//')
    if [ -n "${baseline_rev}" ]; then
        source="repo_revision"
        if [ "${baseline_rev}" != "${cur_rev}" ]; then
            LOG_ERROR "baseline stale: repo_revision=${baseline_rev}, current=${cur_rev}, regenerate with gen_caps_baseline.py"
            exit 1
        fi
    elif grep -qE '(^|[[:space:]])image=' "${BASELINE_FILE}" && grep -qE '(^|[[:space:]])kernel=' "${BASELINE_FILE}"; then
        source="image_kernel"
    else
        LOG_ERROR "基线文件 ${BASELINE_FILE} 既无 repo_revision= 也无 image= + kernel= 采数元信息 (期望 'repo_revision=N' 或 '# image=\"...\" kernel=... entries=N'), 实测首行: $(head -n 1 "${BASELINE_FILE}")"
        exit 1
    fi

    # entries= 是采数元信息：条目数与声明不符说明基线被截断/损坏。这时基线集合偏小，
    # 断言会漏掉真实新增，必须判红而不是继续比较。
    declared=$(grep -oE 'entries=[0-9]+' "${BASELINE_FILE}" | tail -n 1 | sed 's/entries=//')
    if [ -z "${declared}" ]; then
        LOG_ERROR "基线文件 ${BASELINE_FILE} 缺少 entries= 采数元信息 (期望首行含 entries=N), 实测首行: $(head -n 1 "${BASELINE_FILE}")"
        exit 1
    fi
    normalize_caps "${BASELINE_FILE}" "${TEST_DIR}/caps.baseline"
    actual=$(wc -l <"${TEST_DIR}/caps.baseline")
    if [ "${declared}" -ne "${actual}" ]; then
        LOG_ERROR "基线文件 ${BASELINE_FILE} 条目数与 entries= 不一致 (期望 ${declared}, 归一化后实测 ${actual}): 基线被截断或格式损坏"
        exit 1
    fi
    if [ "${actual}" -eq 0 ]; then
        LOG_WARN "基线文件 ${BASELINE_FILE} 声明 0 条记录: 本镜像上任何带 capabilities 的路径都会判红"
    fi
    LOG_INFO "caps baseline: source=${source} file=$(basename -- "${BASELINE_FILE}") entries=${declared} repo_revision=${cur_rev}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"

    # getcap 由 libcap 提供（rpm -q --whatprovides /usr/sbin/getcap 核过）；
    # 镜像没装就走 DNF_INSTALL，装不上判红，绝不带着缺失的 getcap 继续。
    if ! resolve_getcap >/dev/null; then
        install_rc=0
        (DNF_INSTALL "libcap") || install_rc=$?
        if [ "${install_rc}" -ne 0 ]; then
            LOG_ERROR "前置校验失败: DNF_INSTALL libcap 未成功 (期望 dnf -y install libcap 成功, 实测 rc=${install_rc}), getcap 不可用"
            exit 1
        fi
    fi
    GETCAP_BIN=$(resolve_getcap) || {
        LOG_ERROR "前置校验失败: getcap 缺失 (期望 libcap 提供 /usr/sbin/getcap, 实测 command -v getcap 与 /usr/sbin/getcap 都不存在; libcap 已尝试安装)"
        exit 1
    }

    load_baseline
    LOG_INFO "基线: ${BASELINE_FILE} $(wc -l <"${TEST_DIR}/caps.baseline") 条 (归一化后)"

    timeout 120 "${GETCAP_BIN}" -r / >"${TEST_DIR}/caps.raw" 2>"${TEST_DIR}/getcap.err"
    getcap_rc=$?
    # getcap -r / 会因不可读目录往 stderr 打内容；只有"非 0 且完全没有产出"才算扫描失败。
    if [ "${getcap_rc}" -ne 0 ] && [ ! -s "${TEST_DIR}/caps.raw" ]; then
        LOG_ERROR "扫描失败: 命令 '${GETCAP_BIN} -r /' 未成功 (期望 rc=0 或至少一行输出, 实测 rc=${getcap_rc} 且输出 0 行), stderr='$(tr '\n' ' ' <"${TEST_DIR}/getcap.err" | head -c 300)'"
        exit 1
    fi
    normalize_caps "${TEST_DIR}/caps.raw" "${TEST_DIR}/caps.current"
    # feature-test-mugen 的日志约定：LOG_* 逐条 fork，清单一次性输出、明细落文件。
    LOG_INFO "当前带文件 capabilities 的路径 $(wc -l <"${TEST_DIR}/caps.current") 条 (原始输出 ${TEST_DIR}/caps.raw)"$'\n'"$(cat "${TEST_DIR}/caps.current")"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    caps_delta "${TEST_DIR}/caps.baseline" "${TEST_DIR}/caps.current" "${TEST_DIR}/caps.new" "${TEST_DIR}/caps.reduced"
    new_count=$(wc -l <"${TEST_DIR}/caps.new")
    reduced_count=$(wc -l <"${TEST_DIR}/caps.reduced")

    if [ "${reduced_count}" -gt 0 ]; then
        LOG_INFO "收紧/减少 ${reduced_count} 条 (不是问题, 只记录):"$'\n'"$(cat "${TEST_DIR}/caps.reduced")"
    fi
    if [ "${new_count}" -gt 0 ]; then
        LOG_INFO "基线外 capabilities ${new_count} 条 (提权面变大):"$'\n'"$(cat "${TEST_DIR}/caps.new")"
    fi

    test "${new_count}" -eq 0
    delta_rc=$?
    CHECK_RESULT "${delta_rc}" 0 0 "object=getcap -r / capabilities 相对基线 ${BASELINE_FILE} expected 0 条基线外条目 actual ${new_count} 条: $(tr '\n' ' ' <"${TEST_DIR}/caps.new" | head -c 600)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

case "${1:-}" in
    --caps-selftest)
        caps_selftest
        exit $?
        ;;
    --collect)
        collect_baseline
        exit $?
        ;;
esac

main "$@"
