#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F05: EDAC mc0 exposes numeric ce_count/ue_count
# @TC     : TC-FT-KERN-27

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
MC=/sys/devices/system/edac/mc/mc0

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    if [ ! -d "${MC}" ]; then
        fixture_skip no_edac "no EDAC memory controller at ${MC}"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ce=$(cat "${MC}/ce_count" 2>/dev/null)
    ue=$(cat "${MC}/ue_count" 2>/dev/null)
    LOG_INFO "ce_count='${ce}' ue_count='${ue}'"

    numeric=no
    case "${ce}" in
    '' | *[!0-9]*) ;;
    *)
        case "${ue}" in
        '' | *[!0-9]*) ;;
        *) numeric=yes ;;
        esac
        ;;
    esac
    assert_eq "numeric=${numeric}" \
        "numeric=yes" \
        "EDAC mc0 ce_count/ue_count must be readable integers (F05): ce=${ce} ue=${ue}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
