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
# @Desc      :   File permission: on-disk SUID files match the rpm-recorded mode bits (0 unexpected, 0 drift)
# @TC        :   TC-SEC-FP-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_file_permission_12_suid_baseline"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 期望值取自 rpm 数据库本身（每个已装包声明的文件 mode 位），不依赖外部
    # 写死的发行版基线文件：基线文件不在运行目录/未随包分发时，用例会退化成
    # "找不到基线 ⇒ 恒红"，与"系统多出 SUID 文件"这个被测行为无关。
    # 判据因此是双向一致：
    #   A 磁盘上有 SUID 位、rpm 记录的 mode 位却没有 → 新增/被提权的文件，判红；
    #   B rpm 记录 SUID、磁盘上却没有 SUID 位（或文件已不在）→ mode 被改过，判红。
    timeout 120 rpm -qal --qf '[%{FILEMODES:perms} %{FILENAMES}\n]' \
        >"${TEST_DIR}/rpm-files.txt" 2>"${TEST_DIR}/rpm.err"
    rpm_rc=$?
    if [ "${rpm_rc}" -ne 0 ] || [ ! -s "${TEST_DIR}/rpm-files.txt" ]; then
        LOG_ERROR "Precondition failed: cannot read file modes from the rpm database (rc=${rpm_rc}): $(timeout 10 tr '\n' '|' <"${TEST_DIR}/rpm.err" | head -c 500)"
        exit 1
    fi
    # 只看普通文件（mode 首字符 '-'），第 4 位（user execute）为 s/S 即 rpm 声明的 SUID。
    # 带 SUID 的目录不会出现在 find -type f 的结果里，必须排除，否则会被误判成 drift。
    timeout 30 awk 'substr($1,1,1) == "-" && substr($1,4,1) ~ /[sS]/ { print $2 }' "${TEST_DIR}/rpm-files.txt" \
        | LC_ALL=C timeout 20 sort -u >"${TEST_DIR}/rpm-suid.list"
    if [ ! -s "${TEST_DIR}/rpm-suid.list" ]; then
        LOG_ERROR "Precondition failed: the rpm database declares 0 SUID files, which is implausible (scanned $(timeout 10 wc -l <"${TEST_DIR}/rpm-files.txt") file records from rpm -qal --qf)"
        exit 1
    fi

    timeout 50 find / -xdev -perm -4000 -type f >"${TEST_DIR}/current.list" 2>"${TEST_DIR}/find.err"
    find_rc=$?
    if [ "${find_rc}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: find / -xdev -perm -4000 failed (rc=${find_rc}): $(timeout 10 tr '\n' '|' <"${TEST_DIR}/find.err" | head -c 500)"
        exit 1
    fi
    LC_ALL=C timeout 20 sort -u "${TEST_DIR}/current.list" -o "${TEST_DIR}/current.list"

    timeout 20 comm -13 "${TEST_DIR}/rpm-suid.list" "${TEST_DIR}/current.list" >"${TEST_DIR}/unexpected.list"
    timeout 20 comm -23 "${TEST_DIR}/rpm-suid.list" "${TEST_DIR}/current.list" >"${TEST_DIR}/drift.list"
    unexpected_count=$(timeout 10 grep -Ec . "${TEST_DIR}/unexpected.list")
    drift_count=$(timeout 10 grep -Ec . "${TEST_DIR}/drift.list")

    printf 'object=on-disk SUID set vs rpm-recorded mode bits\nexpected=0 unexpected, 0 drift\nactual=%s unexpected, %s drift\n' \
        "${unexpected_count}" "${drift_count}" >"${TEST_DIR}/evidence.log"
    printf 'rpm-declared SUID entries: %s\n' "$(timeout 10 wc -l <"${TEST_DIR}/rpm-suid.list")" >>"${TEST_DIR}/evidence.log"
    printf 'unexpected (on disk but rpm mode lacks SUID):\n' >>"${TEST_DIR}/evidence.log"
    timeout 10 cat "${TEST_DIR}/unexpected.list" >>"${TEST_DIR}/evidence.log"
    printf 'drift (rpm records SUID but on disk is not SUID):\n' >>"${TEST_DIR}/evidence.log"
    timeout 10 cat "${TEST_DIR}/drift.list" >>"${TEST_DIR}/evidence.log"

    result=0
    if [ "${unexpected_count}" -ne 0 ] || [ "${drift_count}" -ne 0 ]; then
        result=1
        timeout 10 cat "${TEST_DIR}/evidence.log"
    fi
    # 第 5 参是 CHECK_RESULT 的 exit_mode=1（失败即 exit 1），不是"期望失败行号"；
    # 其余 11 例与本例同一模板，没有 4 参/5 参不一致。
    CHECK_RESULT "${result}" 0 0 "object=SUID set vs rpm-recorded modes expected 0 unexpected + 0 drift actual ${unexpected_count} unexpected (on disk, rpm mode not SUID): $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/unexpected.list"); ${drift_count} drift (rpm mode SUID, disk not): $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/drift.list")" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
