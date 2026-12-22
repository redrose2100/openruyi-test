#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K03: /var keeps a download budget for a cross-release upgrade
# @TC     : TC-FT-UPG-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
MIN_MB=512

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd df awk
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    avail_mb=$(df -Pm /var 2>/dev/null | awk 'NR==2 {print $4}')
    enough=no
    [ -n "${avail_mb}" ] && [ "${avail_mb}" -ge "${MIN_MB}" ] && enough=yes
    LOG_INFO "var_available_mb=${avail_mb} required_mb=${MIN_MB} enough=${enough}"

    assert_eq "var_available_mb=${avail_mb} enough=${enough}" \
        "var_available_mb=${avail_mb} enough=yes" \
        "/var must keep at least ${MIN_MB}MB free to stage an upgrade download (K03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
