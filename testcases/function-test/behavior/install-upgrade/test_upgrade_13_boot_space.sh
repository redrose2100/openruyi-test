#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K03: /boot has enough free space for a downloaded upgrade image
# @TC     : TC-FT-UPG-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
MIN_MB=100

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd df awk
    if ! findmnt -n /boot >/dev/null 2>&1; then
        LOG_ERROR "Precondition failed: /boot is not a separate mount; the upgrade precheck cannot read its budget"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    avail_mb=$(df -Pm /boot 2>/dev/null | awk 'NR==2 {print $4}')
    enough=no
    [ -n "${avail_mb}" ] && [ "${avail_mb}" -ge "${MIN_MB}" ] && enough=yes
    LOG_INFO "boot_available_mb=${avail_mb} required_mb=${MIN_MB} enough=${enough}"

    assert_eq "boot_available_mb=${avail_mb} enough=${enough}" \
        "boot_available_mb=${avail_mb} enough=yes" \
        "/boot must keep at least ${MIN_MB}MB free or an upgrade cannot install a new kernel+initramfs (K03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
