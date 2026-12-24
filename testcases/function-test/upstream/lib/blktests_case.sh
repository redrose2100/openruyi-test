#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
#
# @Desc: blktests case shell. A case sets BLKTESTS_GROUP / modules / required
#        commands and calls main; the three framework hooks live here.
#
# Only groups that can run on loop devices (plus software block drivers) are
# wired. A missing loop device is the single allowed skip (exit 255); a missing
# package, tool, module or kernel feature is red.

source "${OET_PATH}/testcases/function-test/upstream/lib/upstream_common.sh"

UPSTREAM_TOOL="blktests"
UPSTREAM_GROUP="${BLKTESTS_GROUP}"
UPSTREAM_BLKTESTS_MODULES="${BLKTESTS_MODULES:-}"
UPSTREAM_BLKTESTS_REQUIRED_CMDS="${BLKTESTS_REQUIRED_CMDS:-}"

function _blktests_extra_preflight() {
    case "${UPSTREAM_GROUP}" in
        throtl)
            if ! grep -qw io /sys/fs/cgroup/cgroup.controllers 2>/dev/null; then
                LOG_ERROR "blktests throtl requires the cgroup v2 io controller, which is not advertised by /sys/fs/cgroup/cgroup.controllers"
                exit 1
            fi
            ;;
        zbd)
            if [ ! -e /sys/module/null_blk/parameters/zoned ]; then
                LOG_ERROR "blktests zbd requires null_blk with the zoned parameter; /sys/module/null_blk/parameters/zoned is missing after modprobe"
                exit 1
            fi
            ;;
    esac
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    _upstream_blktests_preflight
    _blktests_extra_preflight
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    _upstream_blktests_run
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
