#!/usr/bin/bash
# Common driver for the cve-kernel suites.
#
# Each case only names a CVE; the LTP test and its arguments are read from
# ltp_map.json.  LTP decides by behavior (crash/oops, syscall result, exploit
# success), not by package versions.
#
# Exit code mapping (mugen):
#   0   pass  (TPASS, or TWARN which is a pass with warnings)
#   1   fail  (TFAIL/TBROK/unexpected exit)
#   255 skip  (TCONF, test not shipped, ltp not installed, missing mapping)

CVE_LTP_ROOT="${CVE_LTP_ROOT:-/opt/ltp}"
# ltp_map.json 与本脚本同目录：从脚本自身位置推导，目录再搬也不会退回旧路径
# （8c93d6c3e 把整个套件目录搬进 cve/ 之下时漏改这里）。
CVE_LTP_MAP="${CVE_LTP_MAP:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/ltp_map.json}"

function cve_ltp_prepare() {
    if ! command -v python3 >/dev/null 2>&1; then
        LOG_WARN "python3 is required to read $CVE_LTP_MAP"
        exit 255
    fi
    if [ ! -d "$CVE_LTP_ROOT/testcases/bin" ]; then
        LOG_WARN "ltp is not installed or $CVE_LTP_ROOT/testcases/bin is missing"
        exit 255
    fi
    if [ ! -f "$CVE_LTP_MAP" ]; then
        LOG_ERROR "missing LTP CVE mapping: $CVE_LTP_MAP"
        exit 1
    fi

    CVE_LTP_PANIC_ORIG=""
    if [ -w /proc/sys/kernel/panic_on_oops ]; then
        CVE_LTP_PANIC_ORIG="$(cat /proc/sys/kernel/panic_on_oops 2>/dev/null)"
        # Many LTP CVE tests deliberately trigger an Oops.  With the default
        # panic_on_oops=1 the guest dies and the rest of the batch is blocked;
        # run them with panic_on_oops=0 so LTP can report the taint instead.
        echo 0 >/proc/sys/kernel/panic_on_oops 2>/dev/null ||
            LOG_WARN "cannot set panic_on_oops=0, crash-prone tests may panic the guest"
    fi
    CVE_LTP_TAINT_BEFORE="$(cat /proc/sys/kernel/tainted 2>/dev/null || echo 0)"
    CVE_LTP_TMPDIR="$(mktemp -d /tmp/cve_ltp.XXXXXX)"
}

function cve_ltp_cleanup() {
    if [ -n "${CVE_LTP_PANIC_ORIG}" ] && [ -w /proc/sys/kernel/panic_on_oops ]; then
        echo "$CVE_LTP_PANIC_ORIG" >/proc/sys/kernel/panic_on_oops 2>/dev/null || true
    fi
    [ -n "${CVE_LTP_TMPDIR}" ] && rm -rf "$CVE_LTP_TMPDIR"
}

function cve_ltp_check() {
    local cve="$1"
    local entry test kind args path rc taint_after
    local -a ltp_args

    entry="$(python3 - "$CVE_LTP_MAP" "$cve" <<'PY'
import json
import sys

try:
    with open(sys.argv[1], encoding="utf-8") as f:
        entry = json.load(f)[sys.argv[2]]
except Exception:
    sys.exit(1)
print("%s\t%s\t%s" % (entry["test"], entry.get("kind", "binary"),
                      " ".join(entry.get("args", []))))
PY
)" || {
        LOG_ERROR "$cve is not present in $CVE_LTP_MAP"
        exit 1
    }
    IFS=$'\t' read -r test kind args <<<"$entry"
    read -r -a ltp_args <<<"$args"

    path="$CVE_LTP_ROOT/testcases/bin/$test"
    if [ ! -e "$path" ]; then
        LOG_WARN "$cve maps to '$test', but $path is not shipped by the installed ltp package"
        exit 255
    fi

    LOG_INFO "CVE=$cve test=$test kind=$kind args='$args'"
    if [ "$kind" = "shell" ]; then
        (
            cd "$CVE_LTP_ROOT" &&
                LTPROOT="$CVE_LTP_ROOT" TMPDIR="$CVE_LTP_TMPDIR" \
                    PATH="$CVE_LTP_ROOT/testcases/bin:$PATH" \
                    bash "$path" "${ltp_args[@]}"
        )
    else
        (
            cd "$CVE_LTP_ROOT" &&
                LTPROOT="$CVE_LTP_ROOT" TMPDIR="$CVE_LTP_TMPDIR" \
                    PATH="$CVE_LTP_ROOT/testcases/bin:$PATH" \
                    "$path" "${ltp_args[@]}"
        )
    fi
    rc=$?

    taint_after="$(cat /proc/sys/kernel/tainted 2>/dev/null || echo 0)"
    if [ "$taint_after" != "${CVE_LTP_TAINT_BEFORE:-0}" ]; then
        LOG_WARN "CVE=$cve kernel tainted: before=${CVE_LTP_TAINT_BEFORE:-0} after=$taint_after"
    fi
    LOG_INFO "CVE=$cve test=$test rc=$rc taint=${CVE_LTP_TAINT_BEFORE:-0}->$taint_after"

    case "$rc" in
    0)
        return 0
        ;;
    32)
        LOG_WARN "CVE=$cve TCONF: test skipped by LTP (configuration/arch not supported)"
        exit 255
        ;;
    1 | 2)
        LOG_ERROR "CVE=$cve TFAIL/TBROK: LTP reported the vulnerability or an execution error (rc=$rc)"
        exit 1
        ;;
    4)
        LOG_WARN "CVE=$cve TWARN: LTP passed with warnings (rc=4)"
        return 0
        ;;
    *)
        LOG_ERROR "CVE=$cve unexpected LTP exit code rc=$rc"
        exit 1
        ;;
    esac
}
