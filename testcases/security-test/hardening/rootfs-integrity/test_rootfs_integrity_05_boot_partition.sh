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
# @Desc      :   Security test: /boot is either a separate mount or lives on a read-only root
# @TC        :   TC-SEC-RI-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_rootfs_integrity_05_boot_partition"

# 判据（设计文档 §8 口径："/boot 独立分区或只读"）：
#   A /boot 是一个独立挂载点（findmnt 的 TARGET 就是 /boot）→ 通过；
#   B /boot 与根同分区时，根分区必须只读（options 含 ro）→ 通过；
#   C 取不到 /boot 的挂载点（目录不存在或不在任何挂载里）→ 判红。
# 内核与 initramfs 落在可写的根分区上等于启动链可被静默改写，
# 所以"同分区且可写"是这一条的失败态；失败消息把根与 /boot 的挂载明细都打出来。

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

    if [ "${boot_dir_state}" = "absent" ]; then
        LOG_ERROR "/boot 不存在: (期望独立分区或位于只读根分区, 实测 ls -ld /boot: $(timeout 10 ls -ld /boot 2>&1 | tr '\n' '|')); 根 options='${root_opts}'"
    elif [ "${boot_rc}" -ne 0 ] || [ -z "${boot_target}" ]; then
        LOG_ERROR "取不到 /boot 的挂载点: findmnt rc=${boot_rc} target='${boot_target}' (期望 findmnt -T /boot 有输出); stderr: $(tr '\n' '|' <"${TEST_DIR}/boot.err" | head -c 300); ls -ld /boot: $(timeout 10 ls -ld /boot 2>&1 | tr '\n' '|')"
    elif [ "${separate}" -eq 0 ] && [ "${root_ro}" -eq 0 ]; then
        LOG_ERROR "/boot 与根同分区且根可写: /boot 解析到 '${boot_target}' options='${boot_opts}', 根 options='${root_opts}' 不含 ro (期望独立分区或根只读); /proc/mounts 中 /boot: $(timeout 10 grep -E ' /boot ' /proc/mounts 2>&1 | tr '\n' '|')"
    fi

    [ "${boot_dir_state}" = "present" ] && { [ "${separate}" -eq 1 ] || [ "${root_ro}" -eq 1 ]; }
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=/boot 独立分区或只读 expected 独立挂载 或 根只读 actual /boot target='${boot_target}' separate=${separate} root_ro=${root_ro} 根 options='${root_opts}' /boot options='${boot_opts}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
