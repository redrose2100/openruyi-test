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
# 判据自证：用假输入证明扇扫的每条红判据真的会产生 CHECK_RESULT 失败，而不是静默通过。
# 不需要 dnf / rpm / systemd：dnf、rpm、systemctl、journalctl 全部用桩脚本替换，
# 真 CASE 里跑的是同一份 lib/pkgsweep.sh（不复制判据）。
#
# 运行：bash testcases/function-test/packages-sweep/lib/selftest.sh
# 退出码：全部符合预期 0，有任何一条与预期不符 1（自证本身也要能被判红）。
#
# 覆盖的判据：
#   ① 包里声明的二进制缺失            -> 红
#   ① 二进制 --version/--help rc=127  -> 红（模拟缺解释器/缺共享库）
#   ① 二进制 --version 超时 rc=124    -> 红
#   ③ dnf install %post 卡住 rc=124   -> 红
#   ④ unit LoadState=not-found        -> 红
#   ④ systemctl start 非 0            -> 红，且带 journal 末 20 行
#   ④ start=0 但 is-active 非 active  -> 红
#   ④ oneshot unit 跑完是 inactive    -> 不红（防假红负例）
#   正常包（能跑的非 oneshot unit）   -> 不红（防「永远判红」负例）

set -u

SELFTEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SWEEP_DIR=$(cd "${SELFTEST_DIR}/.." && pwd)
REPO_ROOT=$(cd "${SWEEP_DIR}/../../.." && pwd)
export OET_PATH="${REPO_ROOT}"
export PKGSWEEP_LIB="${SWEEP_DIR}/lib/pkgsweep.sh"

# PATH 分隔符随宿主：Linux 是 ':'，Windows（Git Bash / MSYS / 原生 bash）是 ';'。
# 不能只看 uname：这台机器上 uname -s 是 Windows_NT、OSTYPE 是 windows，
# 但 bash 仍是 5.3 —— 两个都看，下面还会对两种分隔符各试一次。
case "${OSTYPE-}$(uname -s)" in
    *windows* | *Windows* | *MINGW* | *MSYS* | *CYGWIN*) PKGSWEEP_PATH_SEP=';' ;;
    *) PKGSWEEP_PATH_SEP=':' ;;
esac

# 不用 trap 收尾：check_trap_override.py 禁止用例目录里的脚本自带 trap ... EXIT，
# 自证脚本不是被测对象，不能占用那个豁免名额。失败时保留现场，成功才删。
#
# 工作目录要满足两件事：能建（有写权限）、bash 能按 PATH 找到里面的桩。
# 第二件在 Windows 上会翻车：C:/Users/<非 ASCII 用户名>/ 这种路径放进 PATH 后
# command -v 直接找不到（实测 dnf: command not found）。所以逐个候选目录试建、
# 试查，第一个真的能解析出桩的才用——找不到就报错退出，绝不静默跳过自证。
function selftest_pick_workdir() {
    local base work
    for base in "${PKGSWEEP_SELFTEST_DIR:-}" "${TMPDIR:-/tmp}" "$(dirname "${REPO_ROOT}")" "."; do
        [ -n "${base}" ] || continue
        mkdir -p "${base}" 2>/dev/null || continue
        work=$(mktemp -d "${base%/}/pkgsweep-selftest.XXXXXX" 2>/dev/null) || continue
        mkdir -p "${work}/stub" 2>/dev/null || {
            rm -rf "${work}"
            continue
        }
        printf '#!/usr/bin/bash\nexit 0\n' >"${work}/stub/dnf"
        chmod +x "${work}/stub/dnf"
        for sep in "${PKGSWEEP_PATH_SEP}" ':' ';'; do
            if PATH="${work}/stub${sep}${PATH}" bash -c 'command -v dnf >/dev/null' 2>/dev/null; then
                PKGSWEEP_PATH_SEP=${sep}
                printf '%s' "${work}"
                return 0
            fi
        done
        rm -rf "${work}"
    done
    return 1
}

WORK=$(selftest_pick_workdir) || {
    echo "SELFTEST SETUP FAILED: 找不到「能建且能进 PATH」的工作目录，自证无法进行" >&2
    exit 1
}
STUB="${WORK}/stub"
export STUB_STATE="${WORK}/state"
export PKGSWEEP_ROOT="${WORK}/ws"
FAKE_UNITS="${WORK}/units"
mkdir -p "${STUB}" "${STUB_STATE}" "${FAKE_UNITS}"

# ---------------------------------------------------------------------------
# 桩：dnf / rpm / systemctl / journalctl
#   dnf install <pkg>  -> 写 state/installed-<pkg>；hangpkg 睡 60s（被 timeout 杀掉）
#   rpm -q <pkg>       -> 有标记就是已装
#   systemctl ...      -> 按 state/unit-<unit>.mode 演三种状态
# ---------------------------------------------------------------------------
cat >"${STUB}/dnf" <<'STUB_DNF'
#!/usr/bin/bash
if [ "$1" = "-y" ]; then
    shift
fi
case "$1" in
    install)
        pkg=$2
        echo "dnf: installing ${pkg} (stub)"
        if [ "${pkg}" = "hangpkg" ]; then
            echo "dnf: running %post for ${pkg}" >&2
            sleep 60
            exit 0
        fi
        : >"${STUB_STATE}/installed-${pkg}"
        echo "dnf: installed ${pkg}"
        exit 0
        ;;
    remove)
        pkg=$2
        rm -f "${STUB_STATE}/installed-${pkg}"
        echo "dnf: removed ${pkg}"
        exit 0
        ;;
esac
echo "dnf: unsupported stub args: $*" >&2
exit 1
STUB_DNF

cat >"${STUB}/rpm" <<'STUB_RPM'
#!/usr/bin/bash
if [ "$1" = "-q" ]; then
    [ -f "${STUB_STATE}/installed-$2" ] && echo "$2-1.0-1.riscv64" && exit 0
    echo "package $2 is not installed" && exit 1
fi
exit 1
STUB_RPM

cat >"${STUB}/journalctl" <<'STUB_JOURNAL'
#!/usr/bin/bash
echo "-- stub journal for $* --"
echo "fakepkg.service: Main process exited, code=exited, status=1/FAILURE"
STUB_JOURNAL

cat >"${STUB}/systemctl" <<'STUB_SYSTEMCTL'
#!/usr/bin/bash
action=$1
shift
case "${action}" in
    is-system-running)
        echo running
        exit 0
        ;;
    show)
        prop=""
        unit=""
        expect_prop=0
        for arg in "$@"; do
            if [ "${arg}" = "-p" ]; then
                expect_prop=1
                continue
            fi
            if [ "${expect_prop}" = "1" ]; then
                prop=${arg}
                expect_prop=0
                continue
            fi
            case "${arg}" in
                --value|-*) ;;
                *) unit=${arg} ;;
            esac
        done
        mode=$(cat "${STUB_STATE}/unit-${unit}.mode" 2>/dev/null || echo notfound)
        case "${prop}" in
            LoadState)
                if [ "${mode}" = "notfound" ]; then echo not-found; else echo loaded; fi
                ;;
            ConditionResult)
                if [ "${mode}" = "condition-no" ]; then echo no; else echo yes; fi
                ;;
            Type)
                if [ "${mode}" = "oneshot-ok" ]; then echo oneshot; else echo simple; fi
                ;;
            *)
                echo ""
                ;;
        esac
        exit 0
        ;;
    is-active)
        quiet=0
        unit=""
        for arg in "$@"; do
            [ "${arg}" = "--quiet" ] && quiet=1
            case "${arg}" in -*) ;; *) unit=${arg} ;; esac
        done
        mode=$(cat "${STUB_STATE}/unit-${unit}.mode" 2>/dev/null || echo notfound)
        live=0
        case "${mode}" in
            # oneshot 跑完本来就是 inactive：桩必须如实回 inactive，否则负例
            # 会被「已 active，本次不启动」提前返回，等于没验到 oneshot 分支。
            active-pass) live=1 ;;
            startpass)
                [ -f "${STUB_STATE}/started-${unit}" ] && live=1
                ;;
        esac
        if [ "${live}" = "1" ]; then
            [ "${quiet}" = "0" ] && echo active
            exit 0
        fi
        [ "${quiet}" = "0" ] && echo inactive
        exit 3
        ;;
    is-failed)
        unit=$1
        mode=$(cat "${STUB_STATE}/unit-${unit}.mode" 2>/dev/null || echo notfound)
        if [ "${mode}" = "startfail" ]; then echo failed; exit 0; fi
        echo inactive
        exit 1
        ;;
    start)
        unit=$1
        mode=$(cat "${STUB_STATE}/unit-${unit}.mode" 2>/dev/null || echo notfound)
        if [ "${mode}" = "startfail" ]; then
            echo "Job for ${unit} failed because the control process exited with error code." >&2
            exit 1
        fi
        if [ "${mode}" = "loaded-inactive" ] || [ "${mode}" = "notfound" ]; then
            exit 0
        fi
        : >"${STUB_STATE}/started-${unit}"
        exit 0
        ;;
    stop|cat)
        exit 0
        ;;
esac
echo "systemctl: unsupported stub args: ${action}" >&2
exit 1
STUB_SYSTEMCTL
chmod +x "${STUB}/dnf" "${STUB}/rpm" "${STUB}/systemctl" "${STUB}/journalctl"
export PATH="${STUB}${PKGSWEEP_PATH_SEP}${PATH}"
for stub in dnf rpm systemctl journalctl; do
    if ! command -v "${stub}" >/dev/null 2>&1; then
        echo "SELFTEST SETUP FAILED: 桩 ${stub} 没有进 PATH（${STUB}），自证无法进行" >&2
        exit 1
    fi
done

# 假 unit 文件：判据先要求 filelists 声明的路径真存在，桩只负责 systemctl 的回应。
for unit in ok.service startfail.service inactive.service oneshot.service missing.service; do
    : >"${FAKE_UNITS}/${unit}"
done

# 假二进制。
# rc=127 用「脚本里 exec 一个不存在的命令」造，不用「#!/nonexistent/interpreter」：
# 在 Windows 上 execve 失败会被 bash 兜底成「当 shell 脚本跑」，rc 反而变 0，
# 那样的假输入证明不了判据。exec 找不到命令时 rc 恒为 127，与缺共享库同源。
BIN_OK="${WORK}/okbin"
BIN_MISSING_DEP="${WORK}/missing-dep"
BIN_HANG="${WORK}/hangbin"
printf '#!/bin/sh\necho "%s 1.0"\n' "okbin" >"${BIN_OK}"
printf '#!/bin/sh\nexec /nonexistent-pkgsweep-dependency "$@"\n' >"${BIN_MISSING_DEP}"
printf '#!/bin/sh\nsleep 30\n' >"${BIN_HANG}"
chmod +x "${BIN_OK}" "${BIN_MISSING_DEP}" "${BIN_HANG}"

export PKGSWEEP_INSTALL_TIMEOUT=2
export PKGSWEEP_PROBE_TIMEOUT=1
export PKGSWEEP_REMOVE_TIMEOUT=5
export PKGSWEEP_SYSTEMCTL_TIMEOUT=10
export PKGSWEEP_JOURNAL_TIMEOUT=5
export PKGSWEEP_LOCK_WAIT=2

FAILED=0

# run_snippet <desc> <expect: red|green> <must-contain> <snippet>
# 在独立子进程里跑同一份 pkgsweep.sh，读回 exec_result 与日志。
# must-contain 是这次判红必须命中的证据片段：没有它，就算 exec_result>0 也不算通过
# ——否则「桩没生效导致 dnf 找不到」这种错误也会被当成「判据生效」，等于自证空转。
function run_snippet() {
    local desc=$1
    local expect=$2
    local must=$3
    local snippet=$4
    local out rc got last_error
    out=$(bash -c '
        source "${OET_PATH}/libs/locallibs/common_lib.sh"
        source "${PKGSWEEP_LIB}"
        pkgsweep_init
        '"${snippet}"'
        printf "exec_result=%s\n" "${exec_result:-0}"
    ' 2>&1)
    rc=$?
    got=$(printf '%s\n' "${out}" | sed -n 's/^exec_result=\([0-9]*\)$/\1/p' | tail -n 1)
    last_error=$(printf '%s\n' "${out}" | grep -o 'FAIL[^"]*' | head -n 1)
    [ -n "${last_error}" ] || last_error=$(printf '%s\n' "${out}" | grep -E '\[ ERROR \]' | head -n 1)

    if [ "${rc}" -eq 255 ] || printf '%s' "${out}" | grep -q '^skip_reason='; then
        printf 'FAIL %-58s 走了 255 skip，判据没被执行（exec_result=%s rc=%s）\n' "${desc}" "${got}" "${rc}"
        printf '%s\n' "${out}" | sed -n '1,6p' | sed 's/^/      | /'
        FAILED=$((FAILED + 1))
        return 1
    fi
    # 证据片段对红绿两种预期都验：绿例也要证明「真的跑到了那一步」，
    # 否则「什么都没跑」和「跑了但没判红」在输出上无法区分。
    if [ -n "${must}" ] && ! printf '%s' "${out}" | grep -F -q -- "${must}"; then
        printf 'FAIL %-58s 输出里没有「%s」——该判据根本没被执行
' "${desc}" "${must}"
        printf '%s\n' "${out}" | sed -n '1,10p' | sed 's/^/      | /'
        FAILED=$((FAILED + 1))
        return 1
    fi
    case "${expect}" in
        red)
            if [ -z "${got}" ] || [ "${got}" -eq 0 ]; then
                printf 'FAIL %-58s 期望判红，实测 exec_result=%s（静默通过！）\n' "${desc}" "${got:-<空>}"
                printf '%s\n' "${out}" | sed -n '1,10p' | sed 's/^/      | /'
                FAILED=$((FAILED + 1))
                return 1
            fi
            printf 'ok   %-58s 判红 exec_result=%s；证据: %s\n' "${desc}" "${got}" "${last_error:-<无 FAIL 文案>}"
            ;;
        green)
            if [ -z "${got}" ]; then
                printf 'FAIL %-58s 拿不到 exec_result，自证本身失效\n' "${desc}"
                FAILED=$((FAILED + 1))
                return 1
            fi
            if [ "${got}" -ne 0 ]; then
                printf 'FAIL %-58s 期望不判红，实测 exec_result=%s（假红）\n' "${desc}" "${got}"
                printf '%s\n' "${out}" | sed -n '1,10p' | sed 's/^/      | /'
                FAILED=$((FAILED + 1))
                return 1
            fi
            printf 'ok   %-58s 不判红 exec_result=0（负例）\n' "${desc}"
            ;;
    esac
    return 0
}

echo "== 包完整性扇扫判据自证（假输入，不需要 dnf/systemd）=="
echo "stub: ${STUB}"
echo

# ① 声明的二进制不存在
run_snippet "① 声明了 ${WORK}/not-there 但文件不存在" red "安装后文件不存在" \
    "pkgsweep_package fakepkg bin:${WORK}/not-there"

# ① 二进制存在但跑起来找不到依赖 -> rc=127（等价于缺共享库/缺子包）
run_snippet "① 二进制 rc=127（exec 一个不存在的依赖）" red "返回码 127" \
    "pkgsweep_package fakepkg2 bin:${BIN_MISSING_DEP}"

# ① 二进制 --version 挂住 -> rc=124
run_snippet "① 二进制 --version 超时 rc=124" red "--version 超时" \
    "pkgsweep_package fakepkg3 bin:${BIN_HANG}"

# ③ %post 卡住 -> dnf 被 timeout 杀掉，rc=124
run_snippet "③ dnf install %post 卡住超时 rc=124" red "dnf install hangpkg 失败" \
    "pkgsweep_package hangpkg bin:${BIN_OK}"

# ④ unit 名与包声明不一致 -> LoadState=not-found
printf 'notfound\n' >"${STUB_STATE}/unit-missing.service.mode"
run_snippet "④ unit LoadState=not-found" red "LoadState" \
    "pkgsweep_package fakepkg4 unit:${FAKE_UNITS}/missing.service"

# ④ systemctl start 非 0
printf 'startfail\n' >"${STUB_STATE}/unit-startfail.service.mode"
run_snippet "④ systemctl start 非 0（带 journal）" red "systemctl start startfail.service 返回码" \
    "pkgsweep_package fakepkg5 unit:${FAKE_UNITS}/startfail.service"

# ④ start 返回 0 但 is-active 不是 active
printf 'loaded-inactive\n' >"${STUB_STATE}/unit-inactive.service.mode"
run_snippet "④ start=0 但 is-active 非 active" red "systemctl is-active inactive.service" \
    "pkgsweep_package fakepkg6 unit:${FAKE_UNITS}/inactive.service"

# ④ 负例：oneshot unit 跑完就是 inactive，不该判红
printf 'oneshot-ok\n' >"${STUB_STATE}/unit-oneshot.service.mode"
run_snippet "④ oneshot unit 正常跑完（负例，不该红）" green "启动完成，is-active=" \
    "pkgsweep_package fakepkg7 unit:${FAKE_UNITS}/oneshot.service"

# 负例：完全正常的包，能跑的二进制 + simple unit 起得来（start 前 inactive，start 后 active）
printf 'startpass\n' >"${STUB_STATE}/unit-ok.service.mode"
run_snippet "正常包（二进制 + simple unit 都正常，负例）" green "启动后 active" \
    "pkgsweep_package fakepkg8 bin:${BIN_OK} unit:${FAKE_UNITS}/ok.service"

# 负例：--version/--help 都返回 1（不认这两个选项的工具）按约定不判红
BIN_NOFLAGS="${WORK}/noflags"
printf '#!/bin/sh\nexit 1\n' >"${BIN_NOFLAGS}"
chmod +x "${BIN_NOFLAGS}"
run_snippet "--version/--help 都返回 1（按约定记日志不判红）" green "按约定不判红" \
    "pkgsweep_package fakepkg9 bin:${BIN_NOFLAGS}"

echo
if [ "${FAILED}" -ne 0 ]; then
    echo "SELFTEST FAILED: ${FAILED} 条与预期不符；现场保留在 ${WORK}"
    exit 1
fi
rm -rf "${WORK}"
echo "SELFTEST PASSED: 红判据全部判红，负例全部不判红"
exit 0
