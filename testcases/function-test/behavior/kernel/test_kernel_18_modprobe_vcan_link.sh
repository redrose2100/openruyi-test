#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F03: modprobe vcan enables a CAN link of type vcan
# @TC     : TC-FT-KERN-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
MOD=vcan
IF=ftvcan18

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd modprobe lsmod ip
    ip link del "${IF}" >/dev/null 2>&1
    modprobe "${MOD}" >/dev/null 2>&1
    if ! grep -qw "${MOD}" /proc/modules; then
        fixture_skip module_builtin "${MOD} is not a loadable module on this kernel"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip link add "${IF}" type vcan >/tmp/ft_kernel_18.add 2>&1
    add_rc=$?
    link_yes=no
    ip link show "${IF}" >/dev/null 2>&1 && link_yes=yes
    sysfs_yes=no
    [ -d "/sys/module/${MOD}" ] && sysfs_yes=yes
    LOG_INFO "add_rc=${add_rc} link=${link_yes} sysfs=${sysfs_yes}"

    assert_eq "add=${add_rc} link=${link_yes} sysfs=${sysfs_yes}" \
        "add=0 link=yes sysfs=yes" \
        "modprobe ${MOD} must allow creating a ${IF} link of type vcan (F03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip link del "${IF}" >/dev/null 2>&1
    rmmod "${MOD}" >/dev/null 2>&1
    rm -f /tmp/ft_kernel_18.add
    LOG_INFO "End to restore the test environment."
}

main "$@"
