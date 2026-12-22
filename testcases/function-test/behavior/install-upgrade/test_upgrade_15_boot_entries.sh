#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K03: the boot loader exposes at least one selectable entry
# @TC     : TC-FT-UPG-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd find ls
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bls_count=$(find /boot/loader/entries -maxdepth 1 -name '*.conf' -type f 2>/dev/null | wc -l | tr -d ' ')
    grub_count=0
    for grub_file in /boot/grub2/grub.cfg /boot/grub/grub.cfg; do
        [ -f "${grub_file}" ] || continue
        one_count=$(grep -cE "^[[:space:]]*menuentry[[:space:]]" "${grub_file}" 2>/dev/null)
        [ "${one_count}" -gt "${grub_count}" ] && grub_count=${one_count}
    done
    entries=$((bls_count + grub_count))
    present=no
    [ "${entries}" -ge 1 ] && present=yes
    LOG_INFO "bls_entries=${bls_count} grub_menuentries=${grub_count} total=${entries} present=${present}"

    assert_eq "boot_entries=${entries} present=${present}" \
        "boot_entries=${entries} present=yes" \
        "a new kernel installed by an upgrade must be selectable: at least one BLS entry or menuentry (K03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
