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
# @Desc      :   Security test: the root filesystem does not use errors=continue; remount-ro/panic or the fs default are recorded
# @TC        :   TC-SEC-RI-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_rootfs_integrity_04_root_mount_options"

# 判据（生效挂载选项，不读 /etc/fstab）：
#   A 显式 `errors=continue` → 判红（I/O 错误后继续以损坏的页缓存运行）；
#   B 显式 `errors=remount-ro` 或 `errors=panic` → 绿；
#   C 完全不含 `errors=` → evidence: root-errors-option=absent，不判红
#     （xfs 等文件系统由内核默认策略接管；fstype=xfs 时一并注明）。
#   显式写了未知 errors= 取值同样判红：不属于上面任一可判定分支。
# 失败时打印根分区的来源设备、文件系统类型与整串生效选项，便于判断是
#   "发行版没写进挂载选项" 还是 "该文件系统根本不支持 errors="。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    root_target=$(timeout 20 findmnt -no TARGET / 2>"${TEST_DIR}/findmnt.err" | head -n 1)
    root_source=$(timeout 20 findmnt -no SOURCE / 2>/dev/null | head -n 1)
    root_fstype=$(timeout 20 findmnt -no FSTYPE / 2>/dev/null | head -n 1)
    root_opts=$(timeout 20 findmnt -no OPTIONS / 2>/dev/null | head -n 1)
    LOG_INFO "根分区: target='${root_target}' source='${root_source}' fstype='${root_fstype}' options='${root_opts}'"
    LOG_INFO "全部挂载点与选项: $(timeout 20 findmnt -no TARGET,OPTIONS 2>&1 | tr '\n' '|' | head -c 600)"

    errors_opt=""
    for opt in errors=remount-ro errors=panic; do
        case ",${root_opts}," in
            *",${opt},"*) errors_opt="${opt}" ;;
        esac
        [ -n "${errors_opt}" ] && break
    done
    errors_continue=0
    case ",${root_opts}," in
        *",errors=continue,"*) errors_continue=1 ;;
    esac
    errors_explicit=0
    case ",${root_opts}," in
        *",errors="*) errors_explicit=1 ;;
    esac

    ok=0
    if [ -z "${root_opts}" ]; then
        LOG_ERROR "取值失败: 取不到根分区生效挂载选项 (期望 findmnt -no OPTIONS / 非空, 实测 '${root_opts}'); stderr: $(tr '\n' '|' <"${TEST_DIR}/findmnt.err" | head -c 300); /proc/mounts 首行: $(head -n 1 /proc/mounts 2>&1 | tr '\n' '|')"
    elif [ "${errors_continue}" -eq 1 ]; then
        LOG_ERROR "根分区使用 errors=continue: options='${root_opts}' 在 I/O 错误后继续运行 (期望 errors=remount-ro 或 errors=panic); source='${root_source}' fstype='${root_fstype}'"
    elif [ -n "${errors_opt}" ]; then
        ok=1
    elif [ "${errors_explicit}" -eq 1 ]; then
        LOG_ERROR "根分区 errors= 取值不在允许集合: options='${root_opts}' 既非 errors=remount-ro/panic 也非 errors=continue; source='${root_source}' fstype='${root_fstype}'"
    else
        evidence="evidence: root-errors-option=absent"
        [ "${root_fstype}" = "xfs" ] && evidence="${evidence} fstype=xfs"
        LOG_INFO "${evidence}"
        ok=1
    fi
    LOG_INFO "命中错误处理策略: '${errors_opt:-<none>}' errors=continue=${errors_continue}"

    [ "${ok}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=根分区挂载选项 expected 不含 errors=continue (remount-ro/panic 绿, 无 errors= 记录 evidence) actual options='${root_opts}' source='${root_source}' fstype='${root_fstype}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
