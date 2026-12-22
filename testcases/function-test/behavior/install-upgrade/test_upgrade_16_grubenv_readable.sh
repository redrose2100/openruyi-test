#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K03: grubenv is present and readable for one-shot rollback boot
# @TC     : TC-FT-UPG-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd grep
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    env_file=""
    for candidate in /boot/grub2/grubenv /boot/efi/EFI/*/grubenv; do
        [ -f "${candidate}" ] && env_file=${candidate} && break
    done
    content=""
    read_ok=no
    if [ -n "${env_file}" ]; then
        content=$(grep -m 1 '^#' "${env_file}" 2>/dev/null)
        [ -n "${content}" ] && read_ok=yes
    fi
    LOG_INFO "grubenv='${env_file}' header='${content}' readable=${read_ok}"

    assert_eq "grubenv_readable=${read_ok} file='${env_file}'" \
        "grubenv_readable=yes file='${env_file}'" \
        "a readable grubenv is required to boot the previous kernel after a failed upgrade (K03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
