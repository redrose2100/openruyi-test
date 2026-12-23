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
# @Desc      :   Security test: fs-verity can be enabled and measured on a temporary file on the distro's own filesystem
# @TC        :   TC-SEC-RI-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_rootfs_integrity_03_fs_verity"

# 判据（行为验证）：
#   在**本机已有文件系统**上造 1MiB 临时文件 → `fsverity enable` 必须成功 →
#   `fsverity measure` 必须输出该文件的 verity 摘要。
# 文件系统选择：依次探 /var/tmp、/tmp、/root、/home，取第一个挂载类型属于
#   ext4/xfs/f2fs/btrfs（内核支持 fs-verity 的文件系统）的目录；一个都没有时判红，
#   并把每个候选目录的挂载类型/选项打印出来（区分"fs 不支持"与"工具坏了"）。
# 不做 loop 自建 ext4：本用例的对象是发行版默认文件系统是否可用 fs-verity。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    install_rc=0
    (DNF_INSTALL "fsverity-utils") || install_rc=$?
    if ! command -v fsverity >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: fsverity 命令不可用 (DNF_INSTALL \"fsverity-utils\" rc=${install_rc}); dnf list --available fsverity-utils: $(timeout 60 dnf list --available fsverity-utils 2>&1 | tail -n 5 | tr '\n' '|')"
        exit 1
    fi
    LOG_INFO "fsverity: $(command -v fsverity) $(timeout 20 fsverity --version 2>&1 | head -n 1)"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    probe_dir=""
    probe_fstype=""
    probe_report=""
    for cand in /var/tmp /tmp /root /home; do
        [ -d "${cand}" ] || continue
        fstype=$(timeout 20 findmnt -no FSTYPE -T "${cand}" 2>/dev/null | tr -d '[:space:]')
        opts=$(timeout 20 findmnt -no OPTIONS -T "${cand}" 2>/dev/null | tr -d '[:space:]')
        probe_report="${probe_report}${cand}(fstype=${fstype:-?},opts=${opts:-?}) "
        case "${fstype}" in
            ext4 | xfs | f2fs | btrfs)
                if [ -z "${probe_dir}" ]; then
                    probe_dir="${cand}"
                    probe_fstype="${fstype}"
                fi
                ;;
        esac
    done
    LOG_INFO "候选目录探测: ${probe_report}"

    if [ -z "${probe_dir}" ]; then
        LOG_ERROR "没有支持 fs-verity 的文件系统挂载点: 期望 /var/tmp 或 /tmp 等目录所在 fs 为 ext4/xfs/f2fs/btrfs 之一, 实测 ${probe_report}; 内核 fs-verity: $(timeout 10 grep -c 'fsverity' /proc/filesystems 2>/dev/null) 处; fsverity 版本: $(timeout 20 fsverity --version 2>&1 | head -n 1)"
        result=1
        CHECK_RESULT "${result}" 0 0 "object=fs-verity expected 在 ext4/xfs/f2fs/btrfs 上 enable+measure 成功 actual 无受支持挂载点: ${probe_report}" 1
        LOG_INFO "End to run test."
        return 0
    fi

    target="${probe_dir}/sec_fsverity_$$_${RANDOM}.img"
    timeout 60 dd if=/dev/urandom of="${target}" bs=1M count=1 2>"${TEST_DIR}/dd.err"
    dd_rc=$?
    if [ "${dd_rc}" -ne 0 ] || [ ! -s "${target}" ]; then
        LOG_ERROR "前置校验失败: 造 1MiB 测试文件失败 (期望 dd rc=0 且文件非空, 实测 rc=${dd_rc} size=$(timeout 10 stat -c '%s' "${target}" 2>&1)); stderr: $(tr '\n' '|' <"${TEST_DIR}/dd.err" | head -c 300)"
        exit 1
    fi
    chmod 0644 "${target}"

    timeout 60 fsverity enable "${target}" >"${TEST_DIR}/enable.out" 2>&1
    enable_rc=$?
    timeout 60 fsverity measure "${target}" >"${TEST_DIR}/measure.out" 2>&1
    measure_rc=$?
    measure_out=$(tr '\n' '|' <"${TEST_DIR}/measure.out" | head -c 400)
    LOG_INFO "target=${target} fstype=${probe_fstype}; enable rc=${enable_rc}; measure rc=${measure_rc} 输出='${measure_out}'"

    if [ "${enable_rc}" -ne 0 ]; then
        LOG_ERROR "fsverity enable 失败: rc=${enable_rc} (期望 0), 输出: $(tr '\n' '|' <"${TEST_DIR}/enable.out" | head -c 500); 所在 fs: ${probe_fstype} 挂载选项=$(timeout 20 findmnt -no OPTIONS -T "${probe_dir}" 2>&1 | tr '\n' '|'); fsverity 版本: $(timeout 20 fsverity --version 2>&1 | head -n 1)"
    fi
    if [ "${measure_rc}" -ne 0 ] || [ -z "${measure_out}" ]; then
        LOG_ERROR "fsverity measure 失败: rc=${measure_rc} 输出='${measure_out}' (期望 rc=0 且输出摘要); 该文件 enable 后属性: $(timeout 10 lsattr "${target}" 2>&1 | tr '\n' '|')"
    fi

    [ "${enable_rc}" -eq 0 ] && [ "${measure_rc}" -eq 0 ] && [ -n "${measure_out}" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=fs-verity on ${probe_fstype}(${probe_dir}) expected enable=0 且 measure 输出摘要 actual enable_rc=${enable_rc} measure_rc=${measure_rc} measure='${measure_out}'" 1

    # 立即删掉测试文件，避免残留未清理的 verity 文件。
    timeout 10 rm -f "${target}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    for leftover in /var/tmp/sec_fsverity_* /tmp/sec_fsverity_*; do
        [ -e "${leftover}" ] || continue
        timeout 10 rm -f "${leftover}" || LOG_WARN "post_test: 删除残留 ${leftover} 失败"
    done
    LOG_INFO "End to restore the test environment."
}

main "$@"
