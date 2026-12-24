#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
#
# @Desc: LTP case shell. A case only sets LTP_GROUP / timeouts / required
#        commands and calls main; the three framework hooks live here so the
#        per-group files stay reviewable.
#
# LTP 20260529 removed runltp: /opt/ltp/runltp is a stub that prints a notice and
# exits 1. The packaged equivalent entry point is /opt/ltp/kirk, which reads the
# same runtest/<group> file and writes a JSON report. See README.md.

source "${OET_PATH}/testcases/function-test/upstream/lib/upstream_common.sh"

UPSTREAM_TOOL="ltp"
UPSTREAM_GROUP="${LTP_GROUP}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    _upstream_ltp_preflight
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    _upstream_ltp_run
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
