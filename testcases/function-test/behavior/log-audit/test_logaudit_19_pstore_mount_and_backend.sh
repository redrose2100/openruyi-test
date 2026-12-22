#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G05: a registered pstore backend exposes the pstore filesystem
# @TC     : TC-FT-LOG-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
MNT=/sys/fs/pstore
MOUNTED_BY_TEST=no

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mount findmnt dmesg
    modprobe pstore >/dev/null 2>&1
    backend=no
    for module in efi_pstore ramoops pstore_blk pstore_zone; do
        [ -d "/sys/module/${module}" ] && backend=yes
    done
    dmesg 2>/dev/null | grep -qiE 'pstore|ramoops' && backend=yes
    if [ "${backend}" = "no" ]; then
        fixture_skip no_pstore_backend "no pstore backend module or dmesg registration on this platform"
    fi
    mkdir -p "${MNT}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if ! mountpoint -q "${MNT}" 2>/dev/null; then
        mount -t pstore pstore "${MNT}" >/tmp/ft_log_19.mount 2>&1
        mount_rc=$?
        [ "${mount_rc}" -eq 0 ] && MOUNTED_BY_TEST=yes
    else
        mount_rc=0
    fi
    fstype=$(findmnt -n -o FSTYPE -T "${MNT}" 2>/dev/null)
    LOG_INFO "mount_rc=${mount_rc} fstype='${fstype}' entries=$(find "${MNT}" -maxdepth 1 -type f 2>/dev/null | wc -l)"

    mounted=no
    [ "${mount_rc}" -eq 0 ] && [ "${fstype}" = "pstore" ] && mounted=yes
    assert_eq "pstore_mounted=${mounted}" \
        "pstore_mounted=yes" \
        "a registered pstore backend must make ${MNT} a mountable pstore filesystem (G05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ "${MOUNTED_BY_TEST}" = "yes" ]; then
        umount "${MNT}" >/dev/null 2>&1
    fi
    rm -f /tmp/ft_log_19.mount
    LOG_INFO "End to restore the test environment."
}

main "$@"
