#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F05: x86 CPUs advertise the MCE feature used by RAS handlers
# @TC     : TC-FT-KERN-30

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd uname grep
    case "$(uname -m)" in
    x86_64 | i?86) ;;
    *) fixture_skip not_x86 "MCE is an x86 RAS feature, uname -m=$(uname -m)" ;;
    esac
    [ -r /proc/cpuinfo ] || { LOG_ERROR "Precondition failed: /proc/cpuinfo not readable"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    flags=$(grep -m 1 '^flags' /proc/cpuinfo)
    mce_present=no
    case " ${flags} " in
    *" mce "*) mce_present=yes ;;
    esac
    LOG_INFO "mce_present=${mce_present} flags='${flags}'"

    assert_eq "mce=${mce_present}" \
        "mce=yes" \
        "the CPU flag set must advertise mce for the RAS/MCE path (F05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
