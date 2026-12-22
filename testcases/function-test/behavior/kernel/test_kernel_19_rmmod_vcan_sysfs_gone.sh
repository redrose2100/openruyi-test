#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F03: after the vcan link is deleted, rmmod removes the module nodes
# @TC     : TC-FT-KERN-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
MOD=vcan
IF=ftvcan19

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd modprobe rmmod ip
    ip link del "${IF}" >/dev/null 2>&1
    modprobe "${MOD}" >/dev/null 2>&1
    if ! grep -qw "${MOD}" /proc/modules; then
        fixture_skip module_builtin "${MOD} is not a loadable module on this kernel"
    fi
    ip link add "${IF}" type vcan >/dev/null 2>&1 || {
        LOG_ERROR "Precondition failed: cannot create ${IF} while ${MOD} is loaded"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip link del "${IF}" >/dev/null 2>&1
    rmmod "${MOD}" >/tmp/ft_kernel_19.rmmod 2>&1
    rmmod_rc=$?
    sysfs_gone=no
    proc_gone=no
    [ ! -d "/sys/module/${MOD}" ] && sysfs_gone=yes
    grep -qw "${MOD}" /proc/modules || proc_gone=yes
    LOG_INFO "rmmod_rc=${rmmod_rc} sysfs_gone=${sysfs_gone} proc_gone=${proc_gone}"

    assert_eq "rmmod=${rmmod_rc} sysfs_gone=${sysfs_gone} proc_gone=${proc_gone}" \
        "rmmod=0 sysfs_gone=yes proc_gone=yes" \
        "after deleting ${IF}, rmmod ${MOD} must remove its sysfs and proc nodes (F03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip link del "${IF}" >/dev/null 2>&1
    rmmod "${MOD}" >/dev/null 2>&1
    rm -f /tmp/ft_kernel_19.rmmod
    LOG_INFO "End to restore the test environment."
}

main "$@"
