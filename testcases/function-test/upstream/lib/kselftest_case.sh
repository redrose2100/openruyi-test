#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
#
# @Desc: kselftest case shell. A case only sets KSFT_GROUP / KSFT_TEST /
#        KSFT_PLAN / timeouts and calls main; the hooks live here so the
#        per-group files stay reviewable.
#
# The kernel selftests live inside the kernel source tree
# (tools/testing/selftests/<group>/<test>). No openRuyi binary package ships
# them, and the test machine must not compile or download anything, so the
# binary is a build product of this repository:
#
#   source   linux-<ver>-<rel>.or.src.rpm -> linux-<ver>.tar.xz, taken from the
#            same openRuyi repository the machine installs packages from
#   build    riscv64 target, `make -C tools/testing/selftests headers` then
#            `make .../selftests/<group>/<test>`
#   product  testcases/function-test/upstream/kselftest/bin/<group>/<test>,
#            pinned by sha256 in kselftest/bin/MANIFEST.tsv
#
# pre_test refuses to run when the binary is missing, not executable, of the
# wrong architecture, or does not match the manifest checksum: all four are
# red, never a skip. A group whose TAP plan does not match the manifest count
# is UNKNOWN (truncated/killed run), never PASS.

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/function-test/upstream/lib/upstream_common.sh"

UPSTREAM_TOOL="kselftest"
UPSTREAM_GROUP="${KSFT_GROUP}/${KSFT_TEST}"
KSFT_MANIFEST="${UPSTREAM_ROOT}/kselftest/bin/MANIFEST.tsv"

function _ksft_manifest_field() {
    # $1 relative product path, $2 column (2 = sha256, 3 = size)
    local path=$1 column=$2 line
    line=$(awk -F '\t' -v p="${path}" '$1 == p { print $0; exit }' "${KSFT_MANIFEST}")
    printf '%s' "${line}" | awk -F '\t' -v c="${column}" '{ print $c }'
}

function _ksft_preflight() {
    _ksft_init
    require_root
    if [ ! -f "${KSFT_MANIFEST}" ]; then
        LOG_ERROR "product manifest is missing: ${KSFT_MANIFEST}"
        exit 1
    fi
    if [ ! -f "${KSFT_BIN}" ]; then
        LOG_ERROR "product binary is missing: ${KSFT_BIN} (the suite ships it; nothing is downloaded at run time)"
        exit 1
    fi
    if [ ! -x "${KSFT_BIN}" ]; then
        LOG_ERROR "product binary is not executable: ${KSFT_BIN} (git checkout without the exec bit?)"
        exit 1
    fi
    local arch want_sha actual_sha
    arch=$(uname -m)
    if [ "${arch}" != "riscv64" ]; then
        LOG_ERROR "product binary targets riscv64 but this machine is ${arch}; the kselftest product is built for the riscv64 kernel only"
        exit 1
    fi
    want_sha=$(_ksft_manifest_field "bin/${KSFT_GROUP}/${KSFT_TEST}" 2)
    if [ -z "${want_sha}" ]; then
        LOG_ERROR "manifest has no checksum row for bin/${KSFT_GROUP}/${KSFT_TEST}"
        exit 1
    fi
    actual_sha=$(sha256sum "${KSFT_BIN}" | awk '{ print $1 }')
    if [ "${actual_sha}" != "${want_sha}" ]; then
        LOG_ERROR "product binary does not match the manifest checksum: expected ${want_sha}, got ${actual_sha}"
        exit 1
    fi
    LOG_INFO "product ${KSFT_GROUP}/${KSFT_TEST} sha256=${actual_sha} size=$(stat -c %s "${KSFT_BIN}") bytes"
}

function _ksft_run() {
    _ksft_init
    local started rc
    started=$(date +%s)
    (
        cd "${UPSTREAM_ROOT}/kselftest" || exit 1
        # shellcheck disable=SC2086
        timeout "${KSFT_TIMEOUT}" "./bin/${KSFT_GROUP}/${KSFT_TEST}" ${KSFT_ARGS:-} \
            >"${UPSTREAM_WORKDIR}/console.log" 2>&1
    )
    rc=$?
    UPSTREAM_DURATION=$(( $(date +%s) - started ))
    LOG_INFO "kselftest group=${UPSTREAM_GROUP} rc=${rc} duration=${UPSTREAM_DURATION}s console=${UPSTREAM_WORKDIR}/console.log"
    if [ "${rc}" -eq 124 ]; then
        LOG_ERROR "group ${UPSTREAM_GROUP} hit the inner timeout ${KSFT_TIMEOUT}; the TAP stream is truncated and cannot be judged PASS"
    fi
    _upstream_parse
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    _ksft_preflight
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    _ksft_run
    _upstream_print_summary
    _upstream_assert_verdict
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    _upstream_cleanup
    _upstream_print_summary
    rm -f "${UPSTREAM_SUMMARY}"
    LOG_INFO "End to restore the test environment."
}
