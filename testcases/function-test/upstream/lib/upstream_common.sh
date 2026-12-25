#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
#
# @Desc: shared runner for the packaged upstream suites (LTP, blktests).
#
# One case = one upstream group. The runner:
#   1. installs the packaged suite from the openRuyi repo and refuses to skip a
#      missing package/tool: it fails red and prints the dnf text;
#   2. runs the upstream entry point (kirk for LTP 20260529, ./check for
#      blktests) with all console output redirected to a temporary file;
#   3. turns the upstream result into exactly one UPSTREAM_RESULT line plus a
#      short evidence block (failed tests only, first 3 lines each);
#   4. judges by manifest/baseline.tsv: known failures are listed with reasons,
#      anything outside that list is red.
#
# The summary is computed once, stored in UPSTREAM_SUMMARY, and printed at the
# end of run_test and again at the end of post_test (rescue path when the case
# is killed). If nothing could be computed, post_test still prints an UNKNOWN
# line so a case can never silently count as "not run".

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

UPSTREAM_ROOT="${OET_PATH}/testcases/function-test/upstream"
UPSTREAM_MANIFEST="${UPSTREAM_ROOT}/manifest/baseline.tsv"
UPSTREAM_REPORT_PY="${UPSTREAM_ROOT}/lib/upstream_report.py"
UPSTREAM_LTP_PACKAGES="ltp bc xfsprogs e2fsprogs btrfs-progs dosfstools ntfs-3g squashfs-tools xorriso attr acl numactl quota expect libaio util-linux findutils gzip tar unzip cpio binutils file gdb which kmod"
UPSTREAM_BLKTESTS_PACKAGES="blktests fio bc device-mapper mdadm blktrace util-linux e2fsprogs xfsprogs kmod which python3"
UPSTREAM_WORKDIR=""
UPSTREAM_SUMMARY=""
UPSTREAM_VERDICT_RC=0
UPSTREAM_SKIP_REASON=""

function _upstream_token() {
    printf '%s' "$1" | tr -cs 'A-Za-z0-9._:-' '_'
}

function _upstream_init_workdir() {
    [ -n "${UPSTREAM_WORKDIR}" ] && return 0
    UPSTREAM_WORKDIR=$(mktemp -d "${TMPDIR:-/tmp}/upstream-${UPSTREAM_TOOL}-XXXXXX") || {
        LOG_ERROR "cannot create a temporary directory under ${TMPDIR:-/tmp}"
        exit 1
    }
    UPSTREAM_SUMMARY="${UPSTREAM_WORKDIR}.summary"
}

function _upstream_install() {
    local packages=$1 pkg sentinel
    if ! dnf --version >/dev/null 2>&1; then
        LOG_ERROR "dnf is not available; cannot install the packaged upstream suite"
        exit 1
    fi
    # Cases of one suite share a machine: after the first install, re-running
    # dnf for every group only adds log noise and minutes. The rpm check makes
    # the shortcut safe when the image or the package set changed underneath.
    sentinel="/tmp/.mugen_upstream_${UPSTREAM_TOOL}_deps.ok"
    if [ -f "${sentinel}" ]; then
        for pkg in ${packages}; do
            rpm -q "${pkg}" >/dev/null 2>&1 || break
        done
        if rpm -q "${pkg}" >/dev/null 2>&1; then
            LOG_INFO "upstream packages already installed, skip dnf (sentinel ${sentinel})"
            return 0
        fi
    fi
    # DNF_INSTALL prints the dnf output (the required evidence) and exits 1 on
    # an install failure, so a missing package is red, never a silent skip.
    DNF_INSTALL "$packages"
    if [ -n "${packages}" ]; then
        touch "${sentinel}"
    fi
}

function _upstream_require_pkg() {
    local pkg query
    for pkg in "$@"; do
        rpm -q "$pkg" >/dev/null 2>&1 && continue
        query=$(dnf repoquery --qf '%{name}-%{version}-%{release}.%{arch}' "$pkg" 2>&1 | head -n 10)
        LOG_ERROR "required package is missing after install: ${pkg}"
        LOG_ERROR "dnf repoquery ${pkg} output: ${query:-<empty>}"
        exit 1
    done
}

function _upstream_require_cmd() {
    local cmd query
    for cmd in "$@"; do
        # Root shells do not always carry /usr/sbin in PATH; the upstream tests
        # invoke these tools by absolute path or with their own PATH.
        if command -v "$cmd" >/dev/null 2>&1 ||
            [ -x "/usr/sbin/${cmd}" ] || [ -x "/sbin/${cmd}" ]; then
            continue
        fi
        query=$(dnf -q provides "*/${cmd}" 2>&1 | head -n 10)
        LOG_ERROR "required command is missing after install: ${cmd}"
        LOG_ERROR "dnf provides */${cmd} output: ${query:-<empty>}"
        exit 1
    done
}

function _upstream_require_module() {
    local module=$1 group=$2 out
    local sysname=${module//-/_}
    out=$(modprobe "$module" 2>&1)
    if [ $? -eq 0 ] || [ -d "/sys/module/${sysname}" ]; then
        return 0
    fi
    LOG_ERROR "kernel module '${module}' required by blktests group '${group}' is unavailable: ${out:-<no modprobe output>}"
    exit 1
}

function _upstream_write_skip() {
    local reason=$1
    _upstream_init_workdir
    printf 'UPSTREAM_RESULT passed=0 failed=0 skipped=0 tool=%s group=%s total=0 broken=0 new_fail=0 verdict=SKIP skip_reason=%s\n' \
        "${UPSTREAM_TOOL}" "${UPSTREAM_GROUP}" "$(_upstream_token "${reason}")" >"${UPSTREAM_SUMMARY}"
}

function _upstream_skip() {
    local reason=$1
    UPSTREAM_SKIP_REASON=${reason}
    _upstream_write_skip "${reason}"
    LOG_WARN "skip: ${reason}"
    exit 255
}

# A free loop device, or exit 255 with an explicit reason. This is the only
# skip granted to blktests: everything else that is missing is red.
function _upstream_require_loop() {
    _upstream_require_cmd modprobe losetup
    local out
    out=$(modprobe loop 2>&1)
    if ! losetup -f >/dev/null 2>&1; then
        _upstream_skip "no free loop device after 'modprobe loop' (modprobe output: ${out:-none}); blktests needs a loop device"
    fi
}

function _upstream_loop_setup() {
    local count=$1 size_mb=$2 index file dev
    UPSTREAM_LOOP_DEVS=()
    for index in $(seq 1 "${count}"); do
        file="${UPSTREAM_WORKDIR}/disk${index}.img"
        truncate -s "${size_mb}M" "${file}" || {
            LOG_ERROR "cannot create loop backing file ${file}; free space under ${UPSTREAM_WORKDIR} is required"
            exit 1
        }
        if ! dev=$(losetup --find --show "${file}" 2>"${UPSTREAM_WORKDIR}/losetup.err"); then
            LOG_ERROR "losetup --find --show ${file} failed: $(cat "${UPSTREAM_WORKDIR}/losetup.err")"
            exit 1
        fi
        UPSTREAM_LOOP_DEVS+=("${dev}")
    done
    printf 'TEST_DEVS=(%s)\n' "${UPSTREAM_LOOP_DEVS[*]}" >"${UPSTREAM_WORKDIR}/blktests.config"
}

function _upstream_loop_cleanup() {
    local dev
    for dev in "${UPSTREAM_LOOP_DEVS[@]:-}"; do
        [ -n "${dev}" ] && losetup -d "${dev}" 2>/dev/null
    done
    UPSTREAM_LOOP_DEVS=()
}

function _upstream_cleanup() {
    _upstream_loop_cleanup
    [ -n "${UPSTREAM_WORKDIR}" ] && rm -rf "${UPSTREAM_WORKDIR}"
}

function _upstream_print_summary() {
    if [ -s "${UPSTREAM_SUMMARY}" ]; then
        cat "${UPSTREAM_SUMMARY}"
        return 0
    fi
    # The case never reached a runnable state (for example it was killed during
    # package installation). Still emit the line, otherwise the platform cannot
    # tell "not run" from "passed with no output".
    printf 'UPSTREAM_RESULT passed=0 failed=0 skipped=0 tool=%s group=%s total=0 broken=0 new_fail=0 verdict=UNKNOWN parse_error=no_result_recorded\n' \
        "${UPSTREAM_TOOL}" "${UPSTREAM_GROUP}"
}

function _upstream_parse() {
    local output rc
    local -a args=(
        --tool "${UPSTREAM_TOOL}"
        --group "${UPSTREAM_GROUP}"
        --baseline "${UPSTREAM_MANIFEST}"
        --kernel "$(uname -r)"
        --version "${UPSTREAM_VERSION:-}"
    )
    case "${UPSTREAM_TOOL}" in
        ltp)
            args+=(--report "${UPSTREAM_WORKDIR}/report.json")
            args+=(--expected "${UPSTREAM_EXPECTED}")
            ;;
        blktests)
            args+=(--results "${UPSTREAM_WORKDIR}/results")
            args+=(--expected-dir "/usr/lib/blktests/tests/${UPSTREAM_GROUP}")
            ;;
        kselftest)
            # The group manifest pins the TAP plan of the shipped binary, so a
            # plan/history drift (new or dropped subtest) is a red UNKNOWN, not
            # a quietly narrower run.
            args+=(--expected "${UPSTREAM_EXPECTED}")
            args+=(--duration "${UPSTREAM_DURATION:-0}")
            ;;
    esac
    [ -f "${UPSTREAM_WORKDIR}/console.log" ] && args+=(--console "${UPSTREAM_WORKDIR}/console.log")

    output=$(python3 "${UPSTREAM_REPORT_PY}" "${args[@]}" 2>"${UPSTREAM_WORKDIR}/parser.err")
    rc=$?
    if [ -z "${output}" ]; then
        output="UPSTREAM_RESULT passed=0 failed=0 skipped=0 tool=${UPSTREAM_TOOL} group=${UPSTREAM_GROUP} total=0 broken=0 new_fail=0 verdict=UNKNOWN parse_error=parser_no_output"
        rc=2
    fi
    printf '%s\n' "${output}" >"${UPSTREAM_SUMMARY}"
    if [ -s "${UPSTREAM_WORKDIR}/parser.err" ]; then
        LOG_ERROR "upstream parser stderr: $(head -n 3 "${UPSTREAM_WORKDIR}/parser.err")"
    fi
    UPSTREAM_VERDICT_RC=${rc}
    return 0
}

function _upstream_assert_verdict() {
    CHECK_RESULT "${UPSTREAM_VERDICT_RC}" 0 0 "upstream verdict is not PASS (parser rc=${UPSTREAM_VERDICT_RC}); see the UPSTREAM_RESULT block above"
}

# ---------------------------------------------------------------------------
# kselftest
# ---------------------------------------------------------------------------

# Shared by every kselftest case. The test binary is a build product committed
# under upstream/kselftest/bin/ and shipped by this repository: no download, no
# compilation on the test machine. See kselftest/README.md for provenance.
function _ksft_init() {
    _upstream_init_workdir
    UPSTREAM_EXPECTED="${KSFT_PLAN:-}"
    KSFT_BIN="${UPSTREAM_ROOT}/kselftest/bin/${KSFT_GROUP}/${KSFT_TEST}"
    UPSTREAM_VERSION="${KSFT_PROVENANCE:-}"
}

function _upstream_ltp_run() {
    _upstream_init_workdir
    UPSTREAM_EXPECTED=$(grep -vcE '^[[:space:]]*(#|$)' "/opt/ltp/runtest/${UPSTREAM_GROUP}" 2>/dev/null)
    if ! printf '%s' "${UPSTREAM_EXPECTED}" | grep -qE '^[0-9]+$'; then
        LOG_ERROR "cannot read /opt/ltp/runtest/${UPSTREAM_GROUP}; the packaged runtest file is missing"
        UPSTREAM_EXPECTED=0
    fi
    UPSTREAM_VERSION=$(cat /opt/ltp/Version 2>/dev/null)
    (
        cd /opt/ltp || exit 1
        LTPROOT=/opt/ltp ./kirk \
            -f "${UPSTREAM_GROUP}" \
            -o "${UPSTREAM_WORKDIR}/report.json" \
            --tmp-dir "${UPSTREAM_WORKDIR}" \
            -T "${LTP_SUITE_TIMEOUT}" \
            -t "${LTP_EXEC_TIMEOUT:-15m}" \
            >"${UPSTREAM_WORKDIR}/console.log" 2>&1
    )
    local rc=$?
    LOG_INFO "kirk group=${UPSTREAM_GROUP} rc=${rc} report=$([ -s "${UPSTREAM_WORKDIR}/report.json" ] && echo present || echo missing)"
    _upstream_parse
}

function _upstream_ltp_preflight() {
    _upstream_init_workdir
    require_root
    _upstream_install "${UPSTREAM_LTP_PACKAGES}"
    _upstream_require_pkg ltp
    _upstream_require_cmd python3 grep awk sed bc mount umount modprobe truncate
    _upstream_require_cmd ${UPSTREAM_LTP_REQUIRED_CMDS:-}
    if [ ! -x /opt/ltp/kirk ]; then
        LOG_ERROR "packaged LTP has no executable /opt/ltp/kirk; runltp in ltp-20260529 is a stub that exits 1 (LTP removed it)"
        exit 1
    fi
    if [ ! -f "/opt/ltp/runtest/${UPSTREAM_GROUP}" ]; then
        LOG_ERROR "packaged LTP has no runtest file /opt/ltp/runtest/${UPSTREAM_GROUP}"
        exit 1
    fi
}

# ---------------------------------------------------------------------------
# blktests
# ---------------------------------------------------------------------------

function _upstream_blktests_preflight() {
    _upstream_init_workdir
    require_root
    _upstream_install "${UPSTREAM_BLKTESTS_PACKAGES}"
    _upstream_require_pkg blktests
    _upstream_require_cmd bash dd gawk blockdev udevadm fio modprobe truncate losetup
    _upstream_require_cmd ${UPSTREAM_BLKTESTS_REQUIRED_CMDS:-}
    if [ ! -x /usr/lib/blktests/check ]; then
        LOG_ERROR "packaged blktests has no executable /usr/lib/blktests/check"
        exit 1
    fi
    [ -d "/usr/lib/blktests/tests/${UPSTREAM_GROUP}" ] || {
        LOG_ERROR "packaged blktests has no group directory /usr/lib/blktests/tests/${UPSTREAM_GROUP}"
        exit 1
    }
    local module
    for module in ${UPSTREAM_BLKTESTS_MODULES:-}; do
        _upstream_require_module "${module}" "${UPSTREAM_GROUP}"
    done
    _upstream_require_loop
    _upstream_loop_setup 2 512
}

function _upstream_blktests_run() {
    _upstream_init_workdir
    local rc
    (
        cd /usr/lib/blktests || exit 1
        ./check \
            -c "${UPSTREAM_WORKDIR}/blktests.config" \
            -o "${UPSTREAM_WORKDIR}/results" \
            "${UPSTREAM_GROUP}" \
            >"${UPSTREAM_WORKDIR}/console.log" 2>&1
    )
    rc=$?
    LOG_INFO "blktests group=${UPSTREAM_GROUP} rc=${rc} results=${UPSTREAM_WORKDIR}/results"
    _upstream_parse
}
