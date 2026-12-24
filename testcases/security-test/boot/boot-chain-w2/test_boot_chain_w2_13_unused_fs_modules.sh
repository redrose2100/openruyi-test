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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   Security test: legacy/foreign filesystems (cramfs/freevxfs/jffs2/hfs/hfsplus/udf) are not registered with the kernel
# @TC        :   TC-SEC-BCW2-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_boot_chain_w2_13_unused_fs"
FS_LIST="cramfs freevxfs jffs2 hfs hfsplus udf"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 10 cat /proc/filesystems >"${TEST_DIR}/filesystems" 2>"${TEST_DIR}/fs.err"
    registered_total=$(grep -cE '[[:space:]][a-z0-9]+$' "${TEST_DIR}/filesystems" 2>/dev/null || true)
    bad=""
    present=""
    for fs in ${FS_LIST}; do
        if grep -qw "${fs}" "${TEST_DIR}/filesystems"; then
            bad="${bad}${fs} "
        fi
    done
    # 正对照：常见根文件系统必须出现，证明 /proc/filesystems 读到了真实内容。
    for fs in ext4 xfs btrfs; do
        if grep -qw "${fs}" "${TEST_DIR}/filesystems"; then
            present="${present}${fs} "
        fi
    done
    LOG_INFO "已注册文件系统 ${registered_total} 个, 常见根文件系统命中: ${present:-<none>}; 不应注册: ${bad:-<none>}"

    result=1
    if [ "${registered_total}" -ge 1 ] && [ -n "${present}" ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=unused-filesystem-modules expected=none-registered actual_registered=%s common=%s bad=%s\n' \
        "${registered_total}" "${present:-none}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 cramfs/freevxfs/jffs2/hfs/hfsplus/udf 均未注册 (已加载即攻击面), 实测已注册: '${bad:-<none>}'; 对照常见 fs: '${present:-<none>}'; /proc/filesystems 总项 ${registered_total}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
