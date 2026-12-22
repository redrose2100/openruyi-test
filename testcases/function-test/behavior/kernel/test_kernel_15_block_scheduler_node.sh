#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F02: a real block device exposes a valid scheduler with a bracketed choice
# @TC     : TC-FT-KERN-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
SCHED_FILE=""

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    SCHED_FILE=$(find /sys/block -maxdepth 3 -path '*/queue/scheduler' -type f 2>/dev/null | head -n 1)
    if [ -z "${SCHED_FILE}" ]; then
        fixture_skip no_block_device "no /sys/block/*/queue/scheduler present"
    fi
    LOG_INFO "scheduler node: ${SCHED_FILE}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    line=$(cat "${SCHED_FILE}" 2>/dev/null)
    current=$(printf '%s\n' "${line}" | sed -n 's/.*\[\([a-zA-Z0-9_-]*\)\].*/\1/p')
    valid=no
    case "${current}" in
    mq-deadline | kyber | bfq | none) valid=yes ;;
    esac
    LOG_INFO "scheduler_line='${line}' current='${current}' valid=${valid}"

    assert_eq "valid=${valid}" \
        "valid=yes" \
        "${SCHED_FILE} must expose a valid bracketed scheduler (F02): line=${line}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
