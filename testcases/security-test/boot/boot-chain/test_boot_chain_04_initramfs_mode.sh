#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: every /boot/initramfs-*.img is mode 0600 owned by root:root, so a normal user cannot inject into the early userspace image
# @TC        :   TC-SEC-BC-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_boot_chain_04_initramfs_mode"
BOOT_DIR="/boot"

# 多份 initramfs 全查（发行版可能同时留 kdump/rescue 镜像）：任何一份不是
# 0600 root:root 都判红。stat -L 解析软链接目标——真正被解包的是目标文件。
# 一份都没有属前置缺失（发行版必须提供可引导的 initramfs），判红。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # lsinitrd 只用于辅助核对镜像内容；不可用时明确标注，不能静默略过。
    if command -v lsinitrd >/dev/null 2>&1; then
        LOG_INFO "lsinitrd 可用: $(command -v lsinitrd)"
    else
        LOG_INFO "lsinitrd UNAVAILABLE reason=lsinitrd-not-found"
    fi

    : >"${TEST_DIR}/images.txt"
    for image in "${BOOT_DIR}"/initramfs-*.img; do
        [ -e "${image}" ] || continue
        printf '%s\n' "${image}" >>"${TEST_DIR}/images.txt"
    done
    total=$(wc -l <"${TEST_DIR}/images.txt")
    if [ "${total}" -eq 0 ]; then
        LOG_ERROR "前置缺失: ${BOOT_DIR}/initramfs-*.img 一个都没有 (期望发行版提供至少一份 initramfs, 实测 0 份); ls -l ${BOOT_DIR}: $(ls -l "${BOOT_DIR}" 2>&1 | tr '\n' ' ' | head -c 500)"
        exit 1
    fi

    # 不合规项逐个 append 到数组，计数用 ${#arr[@]}；不拿含空格的字符串做 tr|grep -c。
    bad_images=()
    detail=""
    while IFS= read -r image; do
        meta=$(timeout 10 stat -L -c '%a %U %G' "${image}" 2>"${TEST_DIR}/stat.err")
        stat_rc=$?
        if [ "${stat_rc}" -ne 0 ]; then
            bad_images+=("${image}(stat-failed)")
            detail="${detail}$(printf '%s: stat rc=%s err=%s' "${image}" "${stat_rc}" "$(tr '\n' ' ' <"${TEST_DIR}/stat.err" | head -c 120)")\n"
            continue
        fi
        mode=${meta%% *}
        rest=${meta#* }
        owner=${rest%% *}
        group=${rest#* }
        detail="${detail}$(printf '%s: mode=%s owner=%s group=%s' "${image}" "${mode}" "${owner}" "${group}")\n"
        if [ "${mode}" != "600" ] || [ "${owner}" != "root" ] || [ "${group}" != "root" ]; then
            bad_images+=("${image}(${mode} ${owner}:${group})")
        fi
    done <"${TEST_DIR}/images.txt"

    LOG_INFO "检查 ${total} 份 initramfs:"$'\n'"$(printf '%b' "${detail}")"
    bad_count=${#bad_images[@]}
    bad_list=""
    for item in "${bad_images[@]}"; do
        bad_list="${bad_list} ${item}"
    done
    LOG_INFO "不合规 ${bad_count} 份: ${bad_list:-<none>}"

    [ "${bad_count}" -eq 0 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=${BOOT_DIR}/initramfs-*.img expected 全部 0600 root:root actual ${total} 份中 ${bad_count} 份不合规:${bad_list:- <none>}; 实测明细: $(printf '%b' "${detail}" | tr '\n' '|')" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
