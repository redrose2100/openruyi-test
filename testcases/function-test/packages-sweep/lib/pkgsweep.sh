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
# 包完整性扇扫检查实现。一例负责 N 个包（N 由套清单按时间预算切分），
# 逐个包跑同一套四步，任一步失败即判红：
#   a. dnf -y install <pkg>（timeout 300）：rc!=0 判红，124 即 %post 卡住
#   b. 包里每个 /usr/bin、/usr/sbin 文件（来自 filelists.xml.gz 的声明，不是装完后 glob）：
#      文件必须存在可执行；timeout 10 跑 --version 与 --help，记 rc；
#      rc ∈ {124,126,127,139} 判红并带原句；两支都非 0 且不属上述 rc 只记 LOG_INFO
#   c. 包里的 /usr/lib/systemd/system/*.service：LoadState 必须 loaded，
#      start 必须 rc=0 且 is-active=active（oneshot 只要求 rc=0 且未 failed），
#      失败带 journalctl 末 20 行
#   d. post_test 卸载：只卸本用例装成功的包，基线镜像里已有的包不动
#
# 断言只用 CHECK_RESULT。255 只给「本环境不可能构造」——即需要 unit 检查而本机没有
# systemd 总线，由用例在 pre_test 里显式 exit 255 并打 skip_reason。
#
# 所有外部命令都带 timeout，不存在无界等待：dnf 300/180s、systemctl 60s、
# journalctl 30s、被测二进制 10s；上一次安装 124 之后等 rpm 锁最多 60s。

PKGSWEEP_ROOT=${PKGSWEEP_ROOT:-/tmp/pkgsweep}
PKGSWEEP_INSTALL_TIMEOUT=${PKGSWEEP_INSTALL_TIMEOUT:-300}
PKGSWEEP_REMOVE_TIMEOUT=${PKGSWEEP_REMOVE_TIMEOUT:-180}
PKGSWEEP_PROBE_TIMEOUT=${PKGSWEEP_PROBE_TIMEOUT:-10}
PKGSWEEP_SYSTEMCTL_TIMEOUT=${PKGSWEEP_SYSTEMCTL_TIMEOUT:-60}
PKGSWEEP_JOURNAL_TIMEOUT=${PKGSWEEP_JOURNAL_TIMEOUT:-30}
PKGSWEEP_LOCK_WAIT=${PKGSWEEP_LOCK_WAIT:-60}

PKGSWEEP_WS=""

# 包名/文件名 -> 工作区文件名片段。包名里的 '+'、'.'、':' 直接拼路径不合法，
# 统一收敛成 [A-Za-z0-9._-]，不截断（靠包名本身唯一）。
function pkgsweep_slug() {
    printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_'
}

# 多行证据压成一行：既不丢行，也不把一条失败消息撑成多行日志。
function pkgsweep_oneline() {
    awk '{ printf "%s%s", sep, $0; sep=" | " }'
}

# 证据只取前 3 行（安装失败的原句、二进制崩溃的原句）。没有输出时给 <空>，
# 免得日志里出现「原句:」后面空一截，看起来像漏打。
function pkgsweep_head3() {
    local text
    text=$(head -n 3 "$1" 2>/dev/null | pkgsweep_oneline)
    printf '%s' "${text:-<空>}"
}

# dnf 的真错误在 stderr，进度条在 stdout。优先取 stderr 的首 3 行，
# 只有 stderr 空时才退回 stdout —— 否则「首 3 行」全是进度行，根因被埋掉。
function pkgsweep_dnf_err3() {
    local log=$1
    local text
    text=$(pkgsweep_head3 "${log}.err")
    if [ "${text}" = "<空>" ]; then
        text=$(pkgsweep_head3 "${log}")
    fi
    printf '%s' "${text}"
}

function pkgsweep_fail() {
    local desc=$1
    LOG_ERROR "${desc}"
    CHECK_RESULT 1 0 0 "${desc}"
}

function pkgsweep_assert() {
    local expect=$1
    local actual=$2
    local desc=$3
    if [ "${actual}" = "${expect}" ]; then
        return 0
    fi
    LOG_ERROR "FAIL ${desc}: 期望=${expect} 实测=${actual}"
    CHECK_RESULT "${actual}" "${expect}" 0 "FAIL ${desc}: 期望=${expect} 实测=${actual}"
}

function pkgsweep_installed() {
    rpm -q "$1" >/dev/null 2>&1
}

# 「不得等于」型断言：用于 is-failed 这类只有两个取值、期望值不是常量的检查。
# CHECK_RESULT 只有「实测 vs 期望」一种比较，所以先归约成 1/0 再断言 0。
function pkgsweep_assert_ne() {
    local unexpected=$1
    local actual=$2
    local desc=$3
    local bad=0
    if [ "${actual}" = "${unexpected}" ]; then
        bad=1
        LOG_ERROR "FAIL ${desc}: 不应为 ${unexpected}，实测=${actual}"
    fi
    CHECK_RESULT "${bad}" 0 0 "FAIL ${desc}: 不应为 ${unexpected}，实测=${actual}"
}

# 工作区按用例脚本名隔离：同一台机器上多个扇扫用例串行跑也不会互相覆盖证据。
function pkgsweep_init() {
    PKGSWEEP_WS="${PKGSWEEP_ROOT}/$(pkgsweep_slug "$(basename "${0%.sh}")")"
    rm -rf "${PKGSWEEP_WS}"
    mkdir -p "${PKGSWEEP_WS}"
    : >"${PKGSWEEP_WS}/installed_by_us"
    : >"${PKGSWEEP_WS}/preinstalled"
    : >"${PKGSWEEP_WS}/units_started"

    # 有 unit 的用例需要 systemd 总线；没有总线（容器镜像）时 unit 断言无法构造，
    # 由用例统一 exit 255，避免把「环境没 systemd」记成「服务起不来」。
    if [ "${SWEEP_HAS_UNITS:-0}" = "1" ]; then
        if ! command -v systemctl >/dev/null 2>&1; then
            printf 'skip_reason=systemd-not-available\n'
            LOG_WARN "skip: 本用例含 systemd unit 检查，但环境里没有 systemctl"
            exit 255
        fi
        # is-system-running 在 degraded/starting 时也返回非 0，但那几个状态总线是通的、
        # unit 断言照样能构造；只有 offline/unknown/空输出（连不上总线）才跳过。
        local bus_state
        bus_state=$(timeout "${PKGSWEEP_SYSTEMCTL_TIMEOUT}" systemctl is-system-running 2>/dev/null)
        case "${bus_state}" in
            offline | unknown | "")
                printf 'skip_reason=systemd-bus-unavailable:%s\n' "${bus_state:-<空>}"
                LOG_WARN "skip: systemd 总线不可用（状态=${bus_state:-<空>}，容器环境），unit 断言无法构造"
                exit 255
                ;;
        esac
        LOG_INFO "systemd 可用（is-system-running=${bus_state}）"
    fi
    LOG_INFO "扇扫工作区 ${PKGSWEEP_WS}"
}

# 上一次 dnf 因为超时被杀掉时，%post 子进程可能还占着 rpm 锁；有界等它退出，
# 避免把「锁被占」的 rc!=0 记到后面几个包头上。
function pkgsweep_wait_rpm_free() {
    local waited=0
    LOG_WARN "上一次安装超时，等待 rpm/dnf 释放锁（最多 ${PKGSWEEP_LOCK_WAIT}s）"
    while [ "${waited}" -lt "${PKGSWEEP_LOCK_WAIT}" ]; do
        if ! pgrep -x rpm >/dev/null 2>&1 && ! pgrep -x dnf >/dev/null 2>&1; then
            LOG_INFO "rpm/dnf 已退出（等待 ${waited}s）"
            return 0
        fi
        sleep 2
        waited=$((waited + 2))
    done
    LOG_WARN "rpm/dnf 仍在运行（已等 ${waited}s），后续包的安装可能因锁失败"
    return 0
}

# a. 安装。已经装过的包不重复装卸（基线镜像里的 bash/coreutils 卸掉会毁环境），
#    但仍返回 0，让调用方照跑二进制与 unit 检查。
function pkgsweep_install() {
    local pkg=$1
    local log rc
    log="${PKGSWEEP_WS}/install-$(pkgsweep_slug "${pkg}").log"

    if pkgsweep_installed "${pkg}"; then
        printf '%s\n' "${pkg}" >>"${PKGSWEEP_WS}/preinstalled"
        LOG_INFO "包 ${pkg} 已在基线镜像中：不做安装/卸载，只做二进制与 unit 检查"
        return 0
    fi

    LOG_INFO "dnf -y install ${pkg}（timeout ${PKGSWEEP_INSTALL_TIMEOUT}s）"
    timeout -k 10 "${PKGSWEEP_INSTALL_TIMEOUT}" dnf -y install "${pkg}" >"${log}" 2>"${log}.err"
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        # 安装失败也可能已经落库（%post 失败），落库的必须记下来由 post_test 卸掉，
        # 否则残留包装到下一个用例头上去。
        if pkgsweep_installed "${pkg}"; then
            printf '%s\n' "${pkg}" >>"${PKGSWEEP_WS}/installed_by_us"
        fi
        LOG_ERROR "dnf install ${pkg} 失败：期望 rc=0 实测 rc=${rc}，stderr 首 3 行: $(pkgsweep_dnf_err3 "${log}")"
        CHECK_RESULT "${rc}" 0 0 "dnf install ${pkg} 失败：期望 rc=0 实测 rc=${rc}（124=超时，%post 卡住；stderr 首 3 行: $(pkgsweep_dnf_err3 "${log}")）"
        if [ "${rc}" -eq 124 ]; then
            pkgsweep_wait_rpm_free
        fi
        return 1
    fi

    rpm -q "${pkg}" >/dev/null 2>&1
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "dnf install ${pkg} 返回 0 但 rpm -q 仍非 0：期望包已入库 实测未入库"
        CHECK_RESULT "${rc}" 0 0 "dnf install ${pkg} 返回 0 但 rpm -q 非 0：期望包已入库 实测 rc=${rc}"
        return 1
    fi
    # 确认真的入库之后再记「本用例装的」，避免清理阶段对一个没装上的包再跑一次 dnf remove。
    printf '%s\n' "${pkg}" >>"${PKGSWEEP_WS}/installed_by_us"
    LOG_INFO "dnf install ${pkg} 成功"
    return 0
}

# b. 一个声明在 filelists 里的可执行文件。判据与「两支都非 0 不判红」的取舍写在文件头。
function pkgsweep_check_bin() {
    local pkg=$1
    local path=$2
    local base slug log_version log_help rc_version rc_help detail

    base=$(basename "${path}")
    slug="$(pkgsweep_slug "${pkg}")-$(pkgsweep_slug "${base}")"
    log_version="${PKGSWEEP_WS}/bin-${slug}-version.log"
    log_help="${PKGSWEEP_WS}/bin-${slug}-help.log"

    if [ ! -f "${path}" ]; then
        pkgsweep_fail "包 ${pkg} 声明了 ${path}（filelists），安装后文件不存在"
        return 1
    fi
    if [ ! -x "${path}" ]; then
        pkgsweep_fail "包 ${pkg} 的 ${path} 不可执行：实测 mode=$(stat -c %a "${path}" 2>/dev/null)，期望带执行位"
        return 1
    fi

    timeout -k 2 "${PKGSWEEP_PROBE_TIMEOUT}" "${path}" --version </dev/null >"${log_version}" 2>&1
    rc_version=$?
    timeout -k 2 "${PKGSWEEP_PROBE_TIMEOUT}" "${path}" --help </dev/null >"${log_help}" 2>&1
    rc_help=$?

    case "${rc_version}" in
        124)
            pkgsweep_fail "${path} --version 超时（${PKGSWEEP_PROBE_TIMEOUT}s，rc=124），原句: $(pkgsweep_head3 "${log_version}")"
            return 1
            ;;
        126 | 127 | 139)
            pkgsweep_fail "${path} --version 返回码 ${rc_version}（126=不可执行 127=找不到/加载不了共享库 139=段错误），原句: $(pkgsweep_head3 "${log_version}")"
            return 1
            ;;
    esac
    case "${rc_help}" in
        124)
            pkgsweep_fail "${path} --help 超时（${PKGSWEEP_PROBE_TIMEOUT}s，rc=124），原句: $(pkgsweep_head3 "${log_help}")"
            return 1
            ;;
        126 | 127 | 139)
            pkgsweep_fail "${path} --help 返回码 ${rc_help}（126=不可执行 127=找不到/加载不了共享库 139=段错误），原句: $(pkgsweep_head3 "${log_help}")"
            return 1
            ;;
    esac

    if [ "${rc_version}" -eq 0 ] || [ "${rc_help}" -eq 0 ]; then
        LOG_INFO "${path} 探测通过（--version=${rc_version} --help=${rc_help}）"
        return 0
    fi
    # 两支都非 0、又不是崩溃/超时：很多工具对这两个选项本来就返回 1（用法错误、
    # 需要子命令）。按约定只留日志不当红，避免把「不认 --version」记成缺陷。
    detail="$(pkgsweep_head3 "${log_version}")"
    LOG_INFO "${path} 的 --version/--help 都没返回 0（--version=${rc_version} --help=${rc_help}），按约定不判红；原句: ${detail:-<空>}"
    return 0
}

# 启动失败时附上的 journal 末 20 行（由 -n 20 截断，不在本地再截一次）。
function pkgsweep_unit_journal() {
    local unit=$1
    local out
    if ! command -v journalctl >/dev/null 2>&1; then
        printf 'journalctl 不可用'
        return 0
    fi
    out=$(timeout "${PKGSWEEP_JOURNAL_TIMEOUT}" journalctl -u "${unit}" -n 20 --no-pager 2>&1)
    if [ -z "${out}" ]; then
        printf 'journalctl 无输出'
        return 0
    fi
    printf '%s\n' "${out}" | pkgsweep_oneline
}

# c. 一个声明在 filelists 里的 .service。三态与 per-package 层一致：
#   LoadState != loaded -> unit 本身不可用（not-found/bad-setting/masked），判红；
#   ConditionResult=no  -> 环境条件没满足，不是「服务起不来」，只记日志不启动；
#   其余                -> start 并断言成功（oneshot 类不要求 is-active=active）。
function pkgsweep_check_unit() {
    local pkg=$1
    local path=$2
    local unit load_state load_err load_rc cond cond_rc type start_rc active journal

    unit=$(basename "${path}")
    if [ ! -f "${path}" ]; then
        pkgsweep_fail "包 ${pkg} 声明了 ${path}（filelists），安装后文件不存在"
        return 1
    fi
    case "${unit}" in
        *@.service)
            LOG_INFO "${unit} 是模板 unit（文件名带 @），不实例化、不启动，只核对 LoadState"
            ;;
    esac

    load_state=$(timeout "${PKGSWEEP_SYSTEMCTL_TIMEOUT}" systemctl show -p LoadState --value "${unit}" 2>"${PKGSWEEP_WS}/unit-${unit}.loadstate.err")
    load_rc=$?
    load_err=$(pkgsweep_oneline <"${PKGSWEEP_WS}/unit-${unit}.loadstate.err")
    if [ "${load_rc}" -ne 0 ]; then
        pkgsweep_assert 0 "${load_rc}" "systemctl show -p LoadState ${unit} 返回码（文件 ${path}；stderr: ${load_err:-<空>}）"
        return 1
    fi
    if [ "${load_state}" != "loaded" ]; then
        pkgsweep_assert loaded "${load_state}" "${pkg} 的 unit ${unit} LoadState（文件 ${path}，systemd 没认这个 unit）"
        return 1
    fi
    LOG_INFO "unit ${unit} LoadState=loaded（文件 ${path}）"

    case "${unit}" in
        *@.service)
            return 0
            ;;
    esac

    if timeout "${PKGSWEEP_SYSTEMCTL_TIMEOUT}" systemctl is-active --quiet "${unit}"; then
        LOG_INFO "unit ${unit} 已 active（基线里本来就在跑），本次不启动"
        return 0
    fi

    cond=$(timeout "${PKGSWEEP_SYSTEMCTL_TIMEOUT}" systemctl show -p ConditionResult --value "${unit}" 2>/dev/null)
    cond_rc=$?
    pkgsweep_assert 0 "${cond_rc}" "systemctl show -p ConditionResult ${unit} 返回码"
    if [ "${cond}" = "no" ]; then
        LOG_INFO "unit ${unit} ConditionResult=no（环境条件未满足），本次不启动、不判红"
        return 0
    fi

    type=$(timeout "${PKGSWEEP_SYSTEMCTL_TIMEOUT}" systemctl show -p Type --value "${unit}" 2>/dev/null)
    printf '%s\n' "${unit}" >>"${PKGSWEEP_WS}/units_started"
    timeout -k 10 "${PKGSWEEP_SYSTEMCTL_TIMEOUT}" systemctl start "${unit}" >"${PKGSWEEP_WS}/unit-${unit}.start.log" 2>&1
    start_rc=$?
    active=$(timeout "${PKGSWEEP_SYSTEMCTL_TIMEOUT}" systemctl is-active "${unit}" 2>/dev/null)
    journal=""
    if [ "${start_rc}" -ne 0 ] || [ "${active}" != "active" ]; then
        journal=$(pkgsweep_unit_journal "${unit}")
    fi
    pkgsweep_assert 0 "${start_rc}" "systemctl start ${unit} 返回码（${pkg}；首 3 行: $(pkgsweep_head3 "${PKGSWEEP_WS}/unit-${unit}.start.log")；journal 末 20 行: ${journal:-<空>}）"

    if [ "${type}" = "oneshot" ]; then
        # Type=oneshot 正常跑完就是 inactive，用 is-active=active 断言必然假红；
        # 只要求 start 成功且最终状态不是 failed。
        pkgsweep_assert_ne failed "$(timeout "${PKGSWEEP_SYSTEMCTL_TIMEOUT}" systemctl is-failed "${unit}" 2>/dev/null)" "unit ${unit}（Type=oneshot，${pkg}）start 后 is-failed"
        LOG_INFO "unit ${unit}（Type=oneshot）启动完成，is-active=${active}"
        return 0
    fi
    pkgsweep_assert active "${active}" "systemctl is-active ${unit}（${pkg}；journal 末 20 行: ${journal:-<空>}）"
    LOG_INFO "unit ${unit} 启动后 active"
    return 0
}

# 一个包的完整四步（a->b->c，d 在 post_test）。参数：<pkg> [bin:<路径>|unit:<路径>]...
# 安装失败时只判红一次，不再对未装上的文件重复判红（否则一个 %post 失败会产出一串
# 同因红点，真正的第一现场被埋在中间）。
function pkgsweep_package() {
    local pkg=$1
    shift
    local one rc
    local bin_count=0 unit_count=0

    LOG_INFO "===== 扇扫包 ${pkg}：$# 项声明 ====="
    pkgsweep_install "${pkg}"
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_WARN "包 ${pkg} 安装未成功，跳过它的 $# 项二进制/unit 检查（安装失败已判红）"
        return 1
    fi

    for one in "$@"; do
        case "${one}" in
            bin:*)
                bin_count=$((bin_count + 1))
                pkgsweep_check_bin "${pkg}" "${one#bin:}"
                ;;
            unit:*)
                unit_count=$((unit_count + 1))
                pkgsweep_check_unit "${pkg}" "${one#unit:}"
                ;;
            *)
                pkgsweep_fail "扇扫参数格式错误：${one}（期望 bin:<路径> 或 unit:<路径>）"
                ;;
        esac
    done
    if [ "${bin_count}" -eq 0 ] && [ "${unit_count}" -eq 0 ]; then
        LOG_WARN "包 ${pkg} 没有任何声明项，只做了安装检查"
    fi
    LOG_INFO "===== 扇扫包 ${pkg} 完成：bin=${bin_count} unit=${unit_count} ====="
    return 0
}

# d. post_test 清理：先停本用例启动的 unit，再卸本用例装成功的包。
# 卸载失败只打 WARN：清理失败不该把「已经判过红的用例」再改一次判定，
# 但必须留下人可追的现场。
function pkgsweep_cleanup() {
    local one rc
    [ -n "${PKGSWEEP_WS}" ] && [ -d "${PKGSWEEP_WS}" ] || return 0

    if [ -s "${PKGSWEEP_WS}/units_started" ]; then
        while IFS= read -r one; do
            [ -n "${one}" ] || continue
            timeout "${PKGSWEEP_SYSTEMCTL_TIMEOUT}" systemctl stop "${one}" >/dev/null 2>&1 ||
                LOG_WARN "systemctl stop ${one} 失败，请手工确认服务状态"
        done <"${PKGSWEEP_WS}/units_started"
    fi

    if [ -s "${PKGSWEEP_WS}/installed_by_us" ]; then
        # 倒序卸载：后装的先卸，减少 shared 依赖被提前摘掉的机会。
        while IFS= read -r one; do
            [ -n "${one}" ] || continue
            timeout -k 10 "${PKGSWEEP_REMOVE_TIMEOUT}" dnf -y remove "${one}" \
                >"${PKGSWEEP_WS}/cleanup-remove-$(pkgsweep_slug "${one}").log" 2>&1
            rc=$?
            if [ "${rc}" -ne 0 ]; then
                LOG_WARN "dnf remove ${one} 失败（rc=${rc}），请手工确认已卸载: $(pkgsweep_head3 "${PKGSWEEP_WS}/cleanup-remove-$(pkgsweep_slug "${one}").log")"
            else
                LOG_INFO "dnf remove ${one} 成功"
            fi
        done < <(awk '{ line[NR] = $0 } END { for (i = NR; i > 0; i--) print line[i] }' "${PKGSWEEP_WS}/installed_by_us")
    fi

    LOG_INFO "扇扫清理完成，证据保留在 ${PKGSWEEP_WS}"
    return 0
}
