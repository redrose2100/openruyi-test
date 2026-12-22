#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : storage A06: with / remounted read-only, a write fails loudly with EROFS
# @TC     : TC-FT-STO-05
#
# 预估 30s。把 / 重新挂成只读再还原风险最高：post_test 无条件 remount,rw，
# 并在 run_test 末尾也先还原一次；remount,ro 不被支持（overlay 根等）时按环境跳过。

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_storage_05_readonly_root"
PROBE="/etc/oeft_ro_probe_$$"

function restore_root_rw() {
    local opts
    opts=$(findmnt -no OPTIONS / 2>/dev/null)
    case ",${opts}," in
    *,ro,*) mount -o remount,rw / >/dev/null 2>&1 ;;
    esac
    return 0
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mount findmnt
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rm -f "${PROBE}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mount -o remount,ro / >"${TEST_DIR}/remount.log" 2>&1
    ro_rc=$?
    if [ "${ro_rc}" -ne 0 ]; then
        restore_root_rw
        # 根是可组合的 overlay/只读介质：本环境无法真造出"可写根改成只读"。
        fixture_skip root_remount_unsupported "mount -o remount,ro / rc=${ro_rc} log=$(tr '\n' ' ' <"${TEST_DIR}/remount.log")"
    fi
    opts=$(findmnt -no OPTIONS / 2>/dev/null)
    LOG_INFO "root options after remount: ${opts}"

    touch "${PROBE}" >"${TEST_DIR}/write.out" 2>&1
    write_rc=$?
    errno=$(tr '\n' ' ' <"${TEST_DIR}/write.out")
    file_state="absent"
    [ -e "${PROBE}" ] && file_state="present"
    restore_root_rw
    rm -f "${PROBE}"

    # A06：写失败必须带明确错误（Read-only file system），且不产生文件。
    case "${errno}" in
    *"Read-only file system"*) errno_state="reported" ;;
    *) errno_state="missing" ;;
    esac
    write_state="succeeded"
    [ "${write_rc}" -ne 0 ] && write_state="failed"
    assert_eq "write=${write_state} errno=${errno_state} file=${file_state}" \
        "write=failed errno=reported file=absent" \
        "write to /etc on a read-only root must fail with EROFS and create nothing"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_root_rw
    rm -f "${PROBE}"
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
