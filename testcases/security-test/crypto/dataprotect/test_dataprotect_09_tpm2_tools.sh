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
# @Desc      :   Security test: the user-space TPM 2.0 tool set exists (tpm2_* commands provided by tpm2-tools)
# @TC        :   TC-SEC-DP-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_dataprotect_09_tpm2_tools"

# 本用例是「能力存在性」探针：判定发行版是否具备用户侧 TPM 2.0 命令能力。
#   - `command -v tpm2_getrandom` 成功：tpm2_* 命令已经可用；
#   - 或 `rpm -q --whatprovides tpm2-tools` rc=0：某个已装包提供了该能力。
# 能力缺失时**先装再判**（契约：工具缺失先装再判）：缺了不装就判红，会把
# 「仓里有包但默认没装」误报成打包缺口。
# 红 = 「装也装不上 / 装了也没有」= 真缺口，不允许改成「取不到就通过」。
# 失败消息必须带 install_rc、安装输出末 3 行、`dnf list --available tpm2-tools`
# 原文前 5 行与本地事实，用来区分「仓里没有该包」「装了仍不可用」。
# 反例自测（另用临时 harness 跑，不入库）：装包失败或装完能力仍缺失时必须转红；
# 已装 / 装完可用时必须转绿。
# 不要求 /dev/tpm0 存在：没有 TPM 硬件的机器上命令能力同样应具备，硬件只打印。

# rpm 查询封装：rc 与输出都落盘，调用方只接 rc。
function rpm_whatprovides() {
    local query="$1"
    local out_file="$2"
    timeout 60 rpm -q --whatprovides "${query}" >"${out_file}" 2>&1
}

# 单一判定：用户侧 TPM 命令能力存在 = tpm2_* 命令在 PATH 上，或有包提供 tpm2-tools。
# 两个入参都是运行期取值，函数返回 0=具备 / 1=缺失。
function tpm2_user_tools_present() {
    local cmd_found="$1"
    local whatprovides_rc="$2"
    [ "${cmd_found}" -eq 1 ] && return 0
    [ "${whatprovides_rc}" -eq 0 ] && return 0
    return 1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 事实 1：用户侧 tpm2 命令是否在 PATH 上。
    tpm2_getrandom_path=$(command -v tpm2_getrandom 2>/dev/null)
    if [ -n "${tpm2_getrandom_path}" ]; then
        cmd_found=1
    else
        cmd_found=0
    fi
    LOG_INFO "fact1 command -v tpm2_getrandom 存在=${cmd_found} 路径='${tpm2_getrandom_path:-<无>}'"

    # 事实 2：哪个包提供 tpm2-tools 这个能力。
    rpm_whatprovides "tpm2-tools" "${TEST_DIR}/whatprovides.out"
    whatprovides_rc=$?
    whatprovides_out=$(tr '\n' '|' <"${TEST_DIR}/whatprovides.out" | head -c 300)
    LOG_INFO "fact2 rpm -q --whatprovides tpm2-tools rc=${whatprovides_rc} 输出='${whatprovides_out}'"

    # 事实 3：底层 TSS 库包状态（区分「工具没装」与「整条 TPM 栈都没有」）。
    timeout 30 rpm -q tpm2-tss >"${TEST_DIR}/tss.out" 2>&1
    tss_rc=$?
    tss_out=$(tr '\n' '|' <"${TEST_DIR}/tss.out" | head -c 300)
    LOG_INFO "fact3 rpm -q tpm2-tss rc=${tss_rc} 输出='${tss_out}'"

    # 事实 4：软件 TPM 仿真器（仅记录；测试机上不必有）。
    swtpm_path=$(command -v swtpm 2>/dev/null)
    LOG_INFO "fact4 command -v swtpm 路径='${swtpm_path:-<无>}'"

    # 事实 5：内核 TPM 字符设备（仅记录；无硬件时为 <无>，不影响判定）。
    tpm_devs=$(timeout 10 ls -l /dev/tpm* 2>/dev/null | tr '\n' '|' | head -c 400)
    [ -z "${tpm_devs}" ] && tpm_devs="<无>"
    LOG_INFO "fact5 /dev/tpm*: ${tpm_devs}"

    result=1
    if tpm2_user_tools_present "${cmd_found}" "${whatprovides_rc}"; then
        result=0
    fi
    LOG_INFO "首次判定: result=${result} (0=具备, 1=缺失)"

    # 能力缺失先装再判。DNF_INSTALL 内部 exit 1/255，必须放子 shell；输出落盘
    # 以便把安装输出末 3 行写进失败消息。装完不卸载（见 post_test 注释）。
    install_rc="<未尝试>"
    install_out="<未尝试>"
    if [ "${result}" -ne 0 ]; then
        install_rc=0
        ( DNF_INSTALL "tpm2-tools" >"${TEST_DIR}/install.log" 2>&1 ) || install_rc=$?
        install_out=$(tail -n 3 "${TEST_DIR}/install.log" 2>/dev/null | tr '\n' '|' | head -c 400)
        LOG_INFO "安装尝试: DNF_INSTALL tpm2-tools rc=${install_rc} 输出末 3 行='${install_out}'"

        # 装完重新取证再判，判定口径与首次一致。
        tpm2_getrandom_path=$(command -v tpm2_getrandom 2>/dev/null)
        if [ -n "${tpm2_getrandom_path}" ]; then
            cmd_found=1
        else
            cmd_found=0
        fi
        rpm_whatprovides "tpm2-tools" "${TEST_DIR}/whatprovides.out"
        whatprovides_rc=$?
        whatprovides_out=$(tr '\n' '|' <"${TEST_DIR}/whatprovides.out" | head -c 300)
        timeout 30 rpm -q tpm2-tss >"${TEST_DIR}/tss.out" 2>&1
        tss_rc=$?
        tss_out=$(tr '\n' '|' <"${TEST_DIR}/tss.out" | head -c 300)
        result=1
        if tpm2_user_tools_present "${cmd_found}" "${whatprovides_rc}"; then
            result=0
        fi
        LOG_INFO "安装后判定: cmd 存在=${cmd_found} whatprovides rc=${whatprovides_rc} tpm2-tss rc=${tss_rc} result=${result}"
    fi

    # 证据：仓里到底有没有这个包（安装尝试之后再取，反映最终状态）。
    timeout 60 dnf list --available tpm2-tools >"${TEST_DIR}/dnf_list.out" 2>&1
    dnf_list_rc=$?
    dnf_list_out=$(head -n 5 "${TEST_DIR}/dnf_list.out" | tr '\n' '|' | head -c 600)

    LOG_INFO "判定结果: result=${result} (0=具备, 1=缺失)"

    echo "object=tpm2-user-tools expected=available actual-cmd-found=${cmd_found} actual-whatprovides-rc=${whatprovides_rc} actual-swtpm='${swtpm_path:-<无>}' actual-devs='${tpm_devs}' install-rc=${install_rc} result=${result}" \
        >"${TEST_DIR}/evidence.log"

    CHECK_RESULT "${result}" 0 0 "期望发行版具备用户侧 TPM 2.0 命令能力 (command -v tpm2_getrandom 成功 或 rpm -q --whatprovides tpm2-tools rc=0), 实测 result=${result} (1=缺失); 事实: command -v tpm2_getrandom 存在=${cmd_found} 路径='${tpm2_getrandom_path:-<无>}'; rpm -q --whatprovides tpm2-tools rc=${whatprovides_rc} 输出='${whatprovides_out}'; rpm -q tpm2-tss rc=${tss_rc} 输出='${tss_out}'; command -v swtpm 路径='${swtpm_path:-<无>}'; /dev/tpm*: ${tpm_devs}; 安装: DNF_INSTALL tpm2-tools install_rc=${install_rc} 输出末 3 行='${install_out}'; dnf list --available tpm2-tools rc=${dnf_list_rc} 原文前 5 行: ${dnf_list_out}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 只清临时目录，不卸载本次装进来的包：tpm2-tools/tpm2-tss 保留无害，且
    # 保留它正是「命令能力可用」的证据；卸载会覆盖安装前的原始状态。
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
