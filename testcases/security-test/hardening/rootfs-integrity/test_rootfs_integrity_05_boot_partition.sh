#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: /boot is a separate mount (options recorded) or is recorded as living on the root partition
# @TC        :   TC-SEC-RI-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_rootfs_integrity_05_boot_partition"

# 判据：
#   A /boot 是独立挂载点（findmnt 的 TARGET 就是 /boot）→ 通过，options 原样记录；
#   B /boot 与根同 target → evidence: boot=on-root-partition，不判红
#     （同分区形态由根分区挂载属性和启动链用例负责，不在这里重复判红）；
#   C /boot 目录不存在或取不到挂载点 → 前置缺失，判红。
# 失败消息把根与 /boot 的挂载明细都打出来。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    boot_dir_state="absent"
    [ -d /boot ] && boot_dir_state="present"
    boot_target=""
    boot_opts=""
    boot_rc=1
    if [ "${boot_dir_state}" = "present" ]; then
        boot_line=$(timeout 20 findmnt -no TARGET,OPTIONS -T /boot 2>"${TEST_DIR}/boot.err")
        boot_rc=$?
        boot_target=$(printf '%s\n' "${boot_line}" | head -n 1 | awk '{ print $1 }')
        boot_opts=$(printf '%s\n' "${boot_line}" | head -n 1 | cut -d' ' -f2-)
    fi
    root_opts=$(timeout 20 findmnt -no OPTIONS / 2>/dev/null | head -n 1)
    LOG_INFO "/boot 目录=${boot_dir_state}; /boot 挂载 target='${boot_target}' options='${boot_opts}' (findmnt rc=${boot_rc}); 根 options='${root_opts}'"

    separate=0
    if [ "${boot_rc}" -eq 0 ] && [ "${boot_target}" = "/boot" ]; then
        separate=1
    fi
    root_ro=0
    case ",${root_opts}," in
        *",ro,"*) root_ro=1 ;;
    esac

    ok=0
    if [ "${boot_dir_state}" = "absent" ]; then
        LOG_ERROR "/boot 不存在: (期望独立分区或位于根分区, 实测 ls -ld /boot: $(timeout 10 ls -ld /boot 2>&1 | tr '\n' '|')); 根 options='${root_opts}'"
    elif [ "${boot_rc}" -ne 0 ] || [ -z "${boot_target}" ]; then
        LOG_ERROR "取不到 /boot 的挂载点: findmnt rc=${boot_rc} target='${boot_target}' (期望 findmnt -T /boot 有输出); stderr: $(tr '\n' '|' <"${TEST_DIR}/boot.err" | head -c 300); ls -ld /boot: $(timeout 10 ls -ld /boot 2>&1 | tr '\n' '|')"
    elif [ "${separate}" -eq 1 ]; then
        ok=1
        LOG_INFO "evidence: boot=separate options='${boot_opts}'"
    else
        ok=1
        LOG_INFO "evidence: boot=on-root-partition"
    fi

    [ "${ok}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=/boot 独立分区 expected 可解析挂载点 (独立挂载或记录 on-root 证据) actual /boot target='${boot_target}' separate=${separate} root_ro=${root_ro} 根 options='${root_opts}' /boot options='${boot_opts}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
