#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F03: modprobe dummy creates /sys/module/dummy and a /proc/modules row
# @TC     : TC-FT-KERN-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
MOD=dummy

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd modprobe lsmod
    rmmod "${MOD}" >/dev/null 2>&1
    if [ -d "/sys/module/${MOD}" ] && ! grep -qw "${MOD}" /proc/modules; then
        fixture_skip module_builtin "${MOD} is built into the kernel, cannot load it"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    modprobe "${MOD}" >/tmp/ft_kernel_16.modprobe 2>&1
    modprobe_rc=$?
    sysfs_yes=no
    proc_yes=no
    [ -d "/sys/module/${MOD}" ] && sysfs_yes=yes
    grep -qw "${MOD}" /proc/modules && proc_yes=yes
    LOG_INFO "modprobe_rc=${modprobe_rc} sysfs=${sysfs_yes} proc_modules=${proc_yes}"

    assert_eq "modprobe=${modprobe_rc} sysfs=${sysfs_yes} proc=${proc_yes}" \
        "modprobe=0 sysfs=yes proc=yes" \
        "modprobe ${MOD} must expose /sys/module/${MOD} and a /proc/modules entry (F03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rmmod "${MOD}" >/dev/null 2>&1
    rm -f /tmp/ft_kernel_16.modprobe
    LOG_INFO "End to restore the test environment."
}

main "$@"
