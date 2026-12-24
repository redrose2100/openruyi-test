#!/usr/bin/bash

# Fixture self test for journal_noise.txt and known_blindspots.txt.
#
# Why: an allowlist entry that looks right but never takes effect hides nothing,
# yet makes the allowlist look protected. Two entries were dead exactly like
# that (the 2026-12-16 polkit wording, the 2026-12-16 gpm wording), and the gpm
# one died even with a correct string, because its real journal line never
# survives the prefilter. Testing "grep -F" alone would not catch that class, so
# this script drives the whole filter.
#
# It does not source common_lib.sh (that pulls in the runtime and runs nothing
# useful here). It extracts the source text of _journal_filter() from the
# repository file and evals it, so the tested code is the shipped one.
#
# Per allowlist entry, one case:
#   case_entry <<'ENTRY'      entry byte for byte as in journal_noise.txt
#   case_suppress <<'LINES'   real journal line(s) (full line), must classify SUP
#   case_keep <<'LINES'       same line with one value changed, must classify KEEP
#                             and must count as a blocker under error_pattern=.*
#
# Then:
#   (c) a real line that carries no fail/error must classify PRE, i.e. no
#       allowlist entry can ever suppress it;
#   - every entry of journal_noise.txt has a case, every case belongs to an
#     entry of the file; an entry without a case that matches no real line is
#     reported as a dead entry;
#   - known_blindspots.txt is a ratchet: an entry still open prints
#     "WARN known prefilter blind spot active: <id>" on every run, an entry that
#     is no longer reproducible fails the run (it must be moved into the regular
#     assertions and deleted from the file);
#   - a meta run replays everything on a copy of the allowlist holding the
#     2026-12-16 polkit string that never matched, and asserts that the run
#     fails as a dead entry. Without it this script would only prove that it can
#     pass.
#
# Usage: bash journal_noise_selftest.sh

set -u

SELF="${BASH_SOURCE[0]}"
HERE="$(cd "$(dirname "${SELF}")" && pwd)"
COMMON_LIB="${HERE}/common_lib.sh"
NOISE_FILE="${JOURNAL_NOISE_FILE:-${HERE}/journal_noise.txt}"
BLINDSPOTS_FILE="${BLINDSPOTS_FILE:-${HERE}/known_blindspots.txt}"

failures=0

function fail() {
    echo "FAIL: $*"
    failures=$((failures + 1))
}

# The extraction below depends on the format convention of common_lib.sh: the
# function starts in column 0 with "_journal_filter()" and ends with a line that
# is exactly "}". A heredoc or an indented closing brace inside it would cut the
# extract short, so all three guards must pass before anything is tested.
# tr -d '\r' only makes the extract survive a CRLF working tree (Windows
# checkout); the committed blob is LF and CI is LF, so it is a no-op there.
extracted="$(sed -n '/^_journal_filter()/,/^}/p' "${COMMON_LIB}" | tr -d '\r')"
[ -n "${extracted}" ] || {
    echo "extract failed: _journal_filter not found in ${COMMON_LIB}"
    exit 1
}
eval "${extracted}"
declare -F _journal_filter > /dev/null || {
    echo "extract failed: _journal_filter not defined after eval"
    exit 1
}
[ "$(printf '%s\n' "${extracted}" | wc -l)" -ge 10 ] || {
    echo "extract too short: $(printf '%s\n' "${extracted}" | wc -l) lines"
    exit 1
}

# A Windows checkout is CRLF while the committed blob and the journal lines are
# LF, and grep -F compares bytes, so the allowlist is normalised once here
# instead of every entry carrying a carriage return.
noise_lf="$(mktemp)"
tr -d '\r' < "${NOISE_FILE}" > "${noise_lf}"
JOURNAL_NOISE_FILE="${noise_lf}"
# 不注册 EXIT trap：testcases/** 里任何 trap EXIT 都会覆盖 common_lib.sh 的
# handle_signal，post_test 不再执行；临时文件在 main 的各出口显式删除。

# Classify one raw journal line through the shipped _journal_filter:
# PRE (dropped by the prefilter), SUP (suppressed by an entry) or KEEP.
function classify_line() {
    local kind
    local line
    while IFS='|' read -r kind line; do
        case "${kind}" in
            PRE | SUP | KEEP)
                echo "${kind}"
                return 0
                ;;
        esac
    done < <(printf '%s\n' "$1" | _journal_filter)
    echo "MISSING"
}

declare -a case_entries=()
declare -a case_real=()
declare -a case_variant=()
declare -a file_entries=()
declare -a real_lines=()

CUR_ENTRY=""
CUR_REAL=""
CUR_VARIANT=""

function case_entry() { CUR_ENTRY="$(tr -d '\r')"; }
function case_suppress() { CUR_REAL="$(tr -d '\r')"; }
function case_keep() { CUR_VARIANT="$(tr -d '\r')"; }

function case_run() {
    if [ -z "${CUR_ENTRY}" ]; then
        fail "case declaration without an entry"
        return
    fi
    if [ -z "${CUR_REAL}" ]; then
        fail "case without a real journal line (a): ${CUR_ENTRY}"
        return
    fi
    case_entries+=("${CUR_ENTRY}")
    case_real+=("${CUR_REAL}")
    case_variant+=("${CUR_VARIANT}")
}

function read_file_entries() {
    local line
    while IFS= read -r line; do
        line="${line%$'\r'}"
        case "${line}" in
            '' | '#'*) continue ;;
        esac
        file_entries+=("${line}")
    done < "${NOISE_FILE}"
}

function entry_in_file() {
    local entry
    for entry in "${file_entries[@]}"; do
        [ "${entry}" = "$1" ] && return 0
    done
    return 1
}

function case_index_of() {
    local i
    for i in "${!case_entries[@]}"; do
        if [ "${case_entries[$i]}" = "$1" ]; then
            echo "${i}"
            return 0
        fi
    done
    return 1
}

function evaluate_cases() {
    local i entry line kind
    for i in "${!case_entries[@]}"; do
        entry="${case_entries[$i]}"
        if ! entry_in_file "${entry}"; then
            fail "case declared for an entry that is not in ${NOISE_FILE}: ${entry}"
            continue
        fi
        while IFS= read -r line; do
            [ -n "${line}" ] || continue
            real_lines+=("${line}")
            kind="$(classify_line "${line}")"
            if [ "${kind}" = "SUP" ]; then
                echo "ok(a) SUP: ${entry}"
            else
                fail "(a) real line classified ${kind}, expected SUP for ${entry}  <--  ${line}"
            fi
        done <<< "${case_real[$i]}"
        while IFS= read -r line; do
            [ -n "${line}" ] || continue
            kind="$(classify_line "${line}")"
            if [ "${kind}" != "KEEP" ]; then
                fail "(b) variant line classified ${kind}, expected KEEP for ${entry}  <--  ${line}"
                continue
            fi
            # error_pattern=.* is the default blocker pattern: every KEEP line is
            # a blocker, so a variant that reaches KEEP still fails the case.
            if [ -z "$(printf '%s\n' "${line}" | grep -E '.*' | grep '.')" ]; then
                fail "(b) variant line is not a blocker under error_pattern=.* for ${entry}"
                continue
            fi
            echo "ok(b) KEEP: ${entry}"
        done <<< "${case_variant[$i]}"
    done
}

function detect_dead_entries() {
    local entry line hit kind
    for entry in "${file_entries[@]}"; do
        if case_index_of "${entry}" > /dev/null; then
            continue
        fi
        hit=0
        for line in "${real_lines[@]}"; do
            # The entry itself, against a real line: this is the same substring
            # test that grep -F -f does in _journal_filter.
            if printf '%s\n' "${line}" | grep -qF -e "${entry}"; then
                hit=1
                break
            fi
        done
        if [ "${hit}" -eq 1 ]; then
            fail "allowlist entry has no case of its own, add its real journal line: ${entry}"
        else
            fail "dead entry, it matches none of the fixture real lines: ${entry}"
        fi
    done
}

# (c) The real gpm line: no fail/error, so it is dropped by the prefilter and no
# allowlist entry can ever suppress it. This is the machine readable proof that
# the deleted gpm entry was structurally unable to work.
GPM_LINE="Dec 18 19:08:56 openruyi-7a8e-156a systemd[1]: gpm.service: Can't open PID file '/run/gpm.pid' (yet?) after start: No such file or directory"

function check_prefilter_blind_line() {
    local kind
    kind="$(classify_line "${GPM_LINE}")"
    case "${kind}" in
        PRE) echo "ok(c) PRE: the gpm journal line never reaches the allowlist" ;;
        SUP) fail "(c) the gpm journal line was suppressed, the prefilter expectation is wrong" ;;
        *) fail "(c) the gpm journal line classified ${kind}, expected PRE" ;;
    esac
}

# (c2) Same proof for the "Condition check resulted in ... being skipped."
# noise of the dependency/condition class: no fail/error token, dropped by the
# prefilter, so it can never reach the allowlist and needs no entry. If the
# wording ever changes to something the prefilter keeps, this goes red and the
# line must be re-classified instead of silently staying red at runtime.
CONDITION_LINE="Dec 19 09:26:51 openruyi-7a8e-156a systemd[1]: Condition check resulted in Wait for chrony to synchronize system clock being skipped."

function check_condition_blind_line() {
    local kind
    kind="$(classify_line "${CONDITION_LINE}")"
    case "${kind}" in
        PRE) echo "ok(c2) PRE: the Condition check line never reaches the allowlist" ;;
        SUP) fail "(c2) the Condition check line was suppressed, the prefilter expectation is wrong" ;;
        *) fail "(c2) the Condition check line classified ${kind}, expected PRE" ;;
    esac
}

function trim() {
    sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' <<< "$1"
}

function check_blindspots() {
    local id line target expiry kind
    if [ ! -f "${BLINDSPOTS_FILE}" ]; then
        fail "blindspot ratchet file is missing: ${BLINDSPOTS_FILE}"
        return
    fi
    while IFS='|' read -r id line target expiry; do
        id="$(trim "${id}")"
        case "${id}" in
            '' | '#'*) continue ;;
        esac
        line="$(trim "${line}")"
        target="$(trim "${target}")"
        expiry="$(trim "${expiry}")"
        # Rule 4 of the file header: only constructible log lines. A vague
        # "happens sometimes" entry would turn the file into a bin of things
        # nobody checks, so it is rejected here.
        case "${line}" in
            '' | *偶发* | *有时* | *偶尔* | *sometimes* | *occasionally* | *intermittent*)
                fail "blindspot entry must be a constructible log line: ${id}"
                continue
                ;;
        esac
        if ! printf '%s\n' "${line}" | grep -Eq '^[A-Z][a-z]{2} [ 0-9][0-9] [0-9]{2}:[0-9]{2}:[0-9]{2} ' &&
            ! printf '%s\n' "${line}" | grep -Eqi "fail|error|denied|refused|cannot|can.t|invalid|no such|unknown|warn"; then
            fail "blindspot entry must be a constructible log line: ${id}"
            continue
        fi
        kind="$(classify_line "${line}")"
        if [ "${target}" != "KEEP" ]; then
            fail "blindspot ${id}: unsupported target behaviour ${target}"
            continue
        fi
        case "${kind}" in
            PRE)
                echo "WARN known prefilter blind spot active: ${id} (PRE today, target KEEP, expires: ${expiry})"
                ;;
            KEEP)
                fail "known blind spot ${id} is gone: remove it from known_blindspots.txt and move it into the regular assertions"
                ;;
            *)
                fail "blindspot ${id}: unexpected class ${kind}"
                ;;
        esac
    done < "${BLINDSPOTS_FILE}"
}

function check_meta() {
    local tmp out rc
    tmp="$(mktemp)"
    out="$(mktemp)"
    # The 2026-12-16 polkit string pinned a prefix glib never printed, so it
    # never matched. Put it back in a copy and this script must go red.
    sed 's|^Error opening rules directory: Error opening directory “/run/polkit-1/rules\.d”: .*$|Error opening rules directory: /run/polkit-1/rules.d|' "${NOISE_FILE}" > "${tmp}"
    if ! grep -qxF 'Error opening rules directory: /run/polkit-1/rules.d' "${tmp}"; then
        fail "meta: cannot build the dead entry copy of ${NOISE_FILE}"
        rm -f "${tmp}" "${out}"
        return
    fi
    JOURNAL_NOISE_FILE="${tmp}" bash "${SELF}" --no-meta > "${out}" 2>&1
    rc=$?
    if [ "${rc}" -eq 0 ]; then
        fail "meta: the known dead entry was accepted, this check cannot fail"
    elif ! grep -q "dead entry" "${out}"; then
        fail "meta: the dead entry was rejected for another reason: $(tr '\n' ' ' < "${out}")"
    else
        echo "ok(meta) rejected: known dead entry exit=${rc}"
    fi
    rm -f "${tmp}" "${out}"
}

function main() {
    if [ ! -f "${NOISE_FILE}" ]; then
        echo "FAIL: allowlist not found: ${NOISE_FILE}"
        rm -f "${noise_lf}"
        exit 1
    fi
    read_file_entries
    evaluate_cases
    detect_dead_entries
    check_prefilter_blind_line
    check_condition_blind_line
    check_blindspots
    if [ "${1:-}" != "--no-meta" ]; then
        check_meta
    fi
    rm -f "${noise_lf}"
    if [ "${failures}" -ne 0 ]; then
        echo "journal_noise fixtures: ${failures} failure(s), ${#case_entries[@]} case(s) declared"
        exit 1
    fi
    echo "journal_noise fixtures: ${#case_entries[@]} case(s), ${#file_entries[@]} entr(y|ies) all pass"

}

# ---------------------------------------------------------------------------
# Cases. The (a) lines are full journal lines from the task 189 run, the (b)
# lines are the same line with exactly one value changed.
# ---------------------------------------------------------------------------

case_entry <<'ENTRY'
60-rfkill.rules:2 Failed to resolve group 'rfkill', ignoring: Unknown group
ENTRY
case_suppress <<'LINES'
Dec 18 19:20:01 openruyi-7a8e-156a systemd-udevd[18698]: /usr/lib/udev/rules.d/60-rfkill.rules:2 Failed to resolve group 'rfkill', ignoring: Unknown group
LINES
case_keep <<'LINES'
Dec 18 19:20:01 openruyi-7a8e-156a systemd-udevd[18698]: /usr/lib/udev/rules.d/60-rfkill.rules:2 Failed to resolve group 'audio', ignoring: Unknown group
LINES
case_run

case_entry <<'ENTRY'
Error opening rules directory: Error opening directory “/run/polkit-1/rules.d”: No such file or directory (g-file-error-quark, 4)
ENTRY
case_suppress <<'LINES'
Dec 19 06:08:23 openruyi-7a8e-156a polkitd[1699]: Error opening rules directory: Error opening directory “/run/polkit-1/rules.d”: No such file or directory (g-file-error-quark, 4)
LINES
case_keep <<'LINES'
Dec 19 06:08:23 openruyi-7a8e-156a polkitd[1699]: Error opening rules directory: Error opening directory “/etc/polkit-1/rules.d”: No such file or directory (g-file-error-quark, 4)
LINES
case_run

case_entry <<'ENTRY'
Error opening rules directory: Error opening directory “/usr/local/share/polkit-1/rules.d”: No such file or directory (g-file-error-quark, 4)
ENTRY
case_suppress <<'LINES'
Dec 19 06:08:23 openruyi-7a8e-156a polkitd[1699]: Error opening rules directory: Error opening directory “/usr/local/share/polkit-1/rules.d”: No such file or directory (g-file-error-quark, 4)
LINES
case_keep <<'LINES'
Dec 19 06:08:23 openruyi-7a8e-156a polkitd[1699]: Error opening rules directory: Error opening directory “/etc/polkit-1/rules.d”: No such file or directory (g-file-error-quark, 4)
LINES
case_run

case_entry <<'ENTRY'
directory \"/var/lib/etcd\" exist, but the permission is \"drwxr-x---\"
ENTRY
case_suppress <<'LINES'
Dec 19 05:46:57 openruyi-7a8e-156a etcd[1803]: {"level":"warn","ts":"2026-12-19T05:46:57.208177+0800","caller":"fileutil/fileutil.go:56","msg":"check file permission","error":"directory \"/var/lib/etcd\" exist, but the permission is \"drwxr-x---\". The recommended permission is \"-rwx------\" to prevent possible unprivileged access to the data"}
LINES
case_keep <<'LINES'
Dec 19 05:46:57 openruyi-7a8e-156a etcd[1803]: {"level":"warn","ts":"2026-12-19T05:46:57.208177+0800","caller":"fileutil/fileutil.go:56","msg":"check file permission","error":"directory \"/var/lib/etcd\" exist, but the permission is \"drwxrwxrwx\". The recommended permission is \"-rwx------\" to prevent possible unprivileged access to the data"}
LINES
case_run

case_entry <<'ENTRY'
setting up serving from embedded etcd failed.
ENTRY
case_suppress <<'LINES'
Dec 23 23:20:31 openruyi-7a8e-156a etcd[1924]: {"level":"error","ts":"2026-12-23T23:20:31.225370+0800","caller":"embed/etcd.go:908","msg":"setting up serving from embedded etcd failed.","error":"http: Server closed"}
LINES
case_keep <<'LINES'
Dec 23 23:20:31 openruyi-7a8e-156a etcd[1924]: {"level":"error","ts":"2026-12-23T23:20:31.225370+0800","caller":"embed/etcd.go:908","msg":"failed to start etcd.","error":"http: Server closed"}
LINES
case_run

case_entry <<'ENTRY'
Dependency failed for
ENTRY
case_suppress <<'LINES'
Dec 19 09:26:51 openruyi-7a8e-156a systemd[1]: Dependency failed for Wait for chrony to synchronize system clock.
LINES
case_keep <<'LINES'
Dec 19 09:26:51 openruyi-7a8e-156a systemd[1]: Failed to start Wait for chrony to synchronize system clock.
LINES
case_run

case_entry <<'ENTRY'
failed with result 'dependency'
ENTRY
case_suppress <<'LINES'
Dec 19 09:26:51 openruyi-7a8e-156a systemd[1]: Job chrony-wait.service/start failed with result 'dependency'.
LINES
case_keep <<'LINES'
Dec 19 09:26:51 openruyi-7a8e-156a systemd[1]: Job chrony-wait.service/start failed with result 'timeout'.
LINES
case_run

case_entry <<'ENTRY'
Failed to parse bus message: No such device or address
ENTRY
case_suppress <<'LINES'
Dec 19 18:09:39 openruyi-7a8e-156a systemd-networkd[12812]: Failed to parse bus message: No such device or address
LINES
case_keep <<'LINES'
Dec 19 18:09:39 openruyi-7a8e-156a systemd-networkd[12812]: Failed to parse bus message: Bad message
LINES
case_run

# Cases are declared above this point, so main runs last.
main "$@"
