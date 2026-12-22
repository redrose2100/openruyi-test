#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F03: rmmod dummy removes /sys/module/dummy and the /proc/modules row
# @TC     : TC-FT-KERN-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
MOD=dummy

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd modprobe rmmod
    modprobe "${MOD}" >/dev/null 2>&1
    if ! grep -qw "${MOD}" /proc/modules; then
        fixture_skip module_builtin "${MOD} is not a loadable module on this kernel"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rmmod "${MOD}" >/tmp/ft_kernel_17.rmmod 2>&1
    rmmod_rc=$?
    sysfs_gone=no
    proc_gone=no
    [ ! -d "/sys/module/${MOD}" ] && sysfs_gone=yes
    grep -qw "${MOD}" /proc/modules || proc_gone=yes
    LOG_INFO "rmmod_rc=${rmmod_rc} sysfs_gone=${sysfs_gone} proc_gone=${proc_gone}"

    assert_eq "rmmod=${rmmod_rc} sysfs_gone=${sysfs_gone} proc_gone=${proc_gone}" \
        "rmmod=0 sysfs_gone=yes proc_gone=yes" \
        "rmmod ${MOD} must remove /sys/module/${MOD} and its /proc/modules entry (F03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rmmod "${MOD}" >/dev/null 2>&1
    rm -f /tmp/ft_kernel_17.rmmod
    LOG_INFO "End to restore the test environment."
}

main "$@"
