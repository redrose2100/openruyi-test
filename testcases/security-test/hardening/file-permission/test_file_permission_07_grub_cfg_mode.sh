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
# @Date      :   2026-12-21
# @License   :   Mulan PSL v2
# @Desc      :   File permission: the grub.cfg owned by grub2-common is mode 0600
# @TC        :   TC-SEC-FP-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_file_permission_07_grub_cfg_mode"
GRUB_PACKAGES="grub2-common grub2-pc grub2-tools"
EXPECTED_MODE="0600"
EXPECTED_MODE_NUM=$((8#0600))

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 前置缺失时的原文证据：rpm 的 rc+输出、stat 的 rc+原文（不存在也保留 stat 的报错）。
    # mode/owner 一律走 stat -c '%a %U:%G'；不解析 ls -ld 的符号位/时区列（会错位）。
    grub2_q_out=$(timeout 20 rpm -q grub2 2>&1)
    grub2_q_rc=$?
    grub_cfg_stat=$(timeout 10 stat -c '%a %U:%G' /boot/grub2/grub.cfg 2>&1)
    grub_cfg_stat_rc=$?
    grub_evidence="rpm -q grub2 rc=${grub2_q_rc} output=$(printf '%s' "${grub2_q_out}" | tr '\n' '|'); stat -c '%a %U:%G' /boot/grub2/grub.cfg rc=${grub_cfg_stat_rc}: $(printf '%s' "${grub_cfg_stat}" | tr '\n' '|')"
    LOG_INFO "前置原文: ${grub_evidence}"

    timeout 20 rpm -q 'grub2*' >"${TEST_DIR}/grub2.q" 2>"${TEST_DIR}/grub2.q.err"
    grub_q_rc=$?
    if [ "${grub_q_rc}" -ne 0 ] && [ ! -f /boot/grub2/grub.cfg ]; then
        # 被测对象在本镜像不存在属前置缺失，判红而不是 exit 255 跳过：
        # 255 只留给"本环境根本不可能构造"的场景（需要第二台机器、公网源），
        # 跳过会让 grub.cfg 权限这一项在没有 grub 的镜像上永久无人检。
        LOG_ERROR "absent: no grub2 package installed and /boot/grub2/grub.cfg absent, the object under test (grub.cfg mode ${EXPECTED_MODE}) does not exist on this image; ${grub_evidence}"
        exit 1
    fi

    TARGET_PATH=""
    RESOLVED_FROM=""
    : >"${TEST_DIR}/resolution.log"
    for one_pkg in ${GRUB_PACKAGES}; do
        timeout 20 rpm -ql "${one_pkg}" >"${TEST_DIR}/${one_pkg}.list" 2>"${TEST_DIR}/${one_pkg}.err"
        list_rc=$?
        if [ "${list_rc}" -ne 0 ]; then
            printf 'rpm -ql %s: rc=%s (package not installed)\n' "${one_pkg}" "${list_rc}" >>"${TEST_DIR}/resolution.log"
            continue
        fi
        timeout 10 grep -E 'grub\.cfg$' "${TEST_DIR}/${one_pkg}.list" >"${TEST_DIR}/${one_pkg}.cfg"
        grep_rc=$?
        if [ "${grep_rc}" -eq 0 ] && [ -s "${TEST_DIR}/${one_pkg}.cfg" ]; then
            TARGET_PATH=$(timeout 10 head -n 1 "${TEST_DIR}/${one_pkg}.cfg")
            RESOLVED_FROM="rpm:${one_pkg}"
            printf 'resolved from rpm -ql %s: %s\n' "${one_pkg}" "${TARGET_PATH}" >>"${TEST_DIR}/resolution.log"
            break
        fi
        printf 'rpm -ql %s: no grub.cfg entry (grep rc=%s)\n' "${one_pkg}" "${grep_rc}" >>"${TEST_DIR}/resolution.log"
    done

    if [ -z "${TARGET_PATH}" ] && [ -f /boot/grub2/grub.cfg ]; then
        # Fallback for images where no package owns the generated file:
        # on openEuler 24.03 SP2 `rpm -qf /boot/grub2/grub.cfg` returns
        # grub2-pc-2.12-41.oe2403sp2.x86_64 while `rpm -ql grub2-pc` does not
        # list it; the file exists as -rw-r--r-- root root.
        TARGET_PATH="/boot/grub2/grub.cfg"
        RESOLVED_FROM="fallback"
        printf 'resolved from fallback: %s\n' "${TARGET_PATH}" >>"${TEST_DIR}/resolution.log"
    fi

    if [ -z "${TARGET_PATH}" ]; then
        LOG_ERROR "absent: no grub.cfg in rpm -ql grub2-common/grub2-pc/grub2-tools and /boot/grub2/grub.cfg is absent; ${grub_evidence}"
        exit 1
    fi
    if [ ! -e "${TARGET_PATH}" ]; then
        LOG_ERROR "absent: ${TARGET_PATH} resolved from rpm or fallback (RESOLVED_FROM=${RESOLVED_FROM}) does not exist on disk; ${grub_evidence}"
        exit 1
    fi

    owner=$(timeout 20 rpm -qf "${TARGET_PATH}" 2>/dev/null)
    owner_rc=$?
    if [ "${owner_rc}" -ne 0 ] || [ -z "${owner}" ]; then
        if [ "${RESOLVED_FROM}" = "fallback" ]; then
            LOG_INFO "grub.cfg owned by none (fallback path)"
        else
            LOG_INFO "grub.cfg owned by none"
        fi
    else
        LOG_INFO "grub.cfg owned by ${owner}"
    fi

    # 一次 stat 同时取 mode 与 owner；mode 取 %a（八进制），不做 ls -ld 列切分。
    stat_out=$(timeout 10 stat -c '%a %U:%G' "${TARGET_PATH}" 2>"${TEST_DIR}/stat.err")
    stat_rc=$?
    if [ "${stat_rc}" -ne 0 ] || [ -z "${stat_out}" ]; then
        LOG_ERROR "Precondition failed: cannot stat ${TARGET_PATH} rc=${stat_rc} stat_out='${stat_out}': $(timeout 10 cat "${TEST_DIR}/stat.err"); ${grub_evidence}"
        exit 1
    fi
    mode=${stat_out%% *}
    file_owner=${stat_out#* }

    mode_num=$((8#${mode}))
    printf 'object=%s expected=%s actual=%s owner=%s\n' "${TARGET_PATH}" "${EXPECTED_MODE}" "${mode}" "${file_owner}" >"${TEST_DIR}/evidence.log"
    timeout 10 cat "${TEST_DIR}/resolution.log" >>"${TEST_DIR}/evidence.log"
    [ "${mode_num}" -eq "${EXPECTED_MODE_NUM}" ]
    result=$?
    if [ "${result}" -ne 0 ]; then
        timeout 10 cat "${TEST_DIR}/evidence.log"
    fi
    CHECK_RESULT "${result}" 0 0 "object=${TARGET_PATH} expected mode ${EXPECTED_MODE} actual mode ${mode} owner ${file_owner}; ${grub_evidence}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
