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
# @Desc      :   Security test: the root filesystem is mounted with errors=remount-ro or errors=panic
# @TC        :   TC-SEC-RI-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_rootfs_integrity_04_root_mount_options"

# 判据（生效挂载选项，不读 /etc/fstab）：
#   `findmnt -no OPTIONS /` 的生效值必须包含 `errors=remount-ro` 或 `errors=panic`。
# 两者都缺 = 根分区在 I/O 错误后行为未收敛（可能继续以损坏的页缓存运行）。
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

    if [ -z "${root_opts}" ]; then
        LOG_ERROR "取值失败: 取不到根分区生效挂载选项 (期望 findmnt -no OPTIONS / 非空, 实测 '${root_opts}'); stderr: $(tr '\n' '|' <"${TEST_DIR}/findmnt.err" | head -c 300); /proc/mounts 首行: $(head -n 1 /proc/mounts 2>&1 | tr '\n' '|')"
    elif [ -z "${errors_opt}" ]; then
        LOG_ERROR "根分区缺少错误处理策略: options='${root_opts}' 不含 errors=remount-ro 也不含 errors=panic; source='${root_source}' fstype='${root_fstype}'; 该 fs 支持的 errors= 取值: $(timeout 20 grep -i "'errors=" /proc/self/mountinfo 2>/dev/null | head -n 1 | tr '\n' '|')"
    fi
    LOG_INFO "命中错误处理策略: '${errors_opt:-<none>}'"

    [ -n "${errors_opt}" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=根分区挂载选项 expected 含 errors=remount-ro 或 errors=panic actual options='${root_opts}' source='${root_source}' fstype='${root_fstype}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
