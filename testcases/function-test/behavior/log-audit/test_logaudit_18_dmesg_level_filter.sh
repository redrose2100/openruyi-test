#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G05: a level-4 kmsg line appears under --level=warn, not --level=err
# @TC     : TC-FT-LOG-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dmesg
    [ -w /dev/kmsg ] || fixture_skip no_dev_kmsg "/dev/kmsg is missing or not writable"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    marker="ft-log-18-$(date +%s)-$$"
    printf '<4>%s\n' "${marker}" >/dev/kmsg
    sleep 1
    warn_hits=$(dmesg --level=warn 2>/dev/null | grep -cF -- "${marker}")
    err_hits=$(dmesg --level=err 2>/dev/null | grep -cF -- "${marker}")
    LOG_INFO "marker='${marker}' warn_hits=${warn_hits} err_hits=${err_hits}"

    classified=no
    if [ "${warn_hits}" -ge 1 ] && [ "${err_hits}" -eq 0 ]; then
        classified=yes
    fi
    assert_eq "classified=${classified}" \
        "classified=yes" \
        "a <4> kmsg line must be selected by dmesg --level=warn and excluded from --level=err (G05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
