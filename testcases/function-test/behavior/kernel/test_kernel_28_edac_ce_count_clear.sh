#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F05: EDAC ce_count can be cleared to zero through sysfs
# @TC     : TC-FT-KERN-28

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

    printf '0\n' >"${MC}/ce_count" 2>/tmp/ft_kernel_28.write
    write_rc=$?
    after=$(cat "${MC}/ce_count" 2>/dev/null)
    LOG_INFO "write_rc=${write_rc} ce_count_after='${after}' err=$(tr '\n' ' ' </tmp/ft_kernel_28.write)"

    cleared=no
    [ "${write_rc}" -eq 0 ] && [ "${after}" = "0" ] && cleared=yes
    assert_eq "cleared=${cleared}" \
        "cleared=yes" \
        "writing 0 to ${MC}/ce_count must clear the counter to 0 (F05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_kernel_28.write
    LOG_INFO "End to restore the test environment."
}

main "$@"
