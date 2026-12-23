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
# @Desc      :   Security test: the SELinux policy capability exists (a package provides selinux-policy, or /etc/selinux/config is present)
# @TC        :   TC-SEC-SEL-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_selinux_01_policy_available"

# 本用例是「能力存在性」探针：判定发行版是否具备 SELinux 策略能力。
#   - `rpm -q --whatprovides selinux-policy` rc=0：某个已装包提供了该能力
#     （rpm 自动为包自身生成 `<name> = <evr>` 这条 provides）；
#   - 或 /etc/selinux/config 存在：机制文件由打包动作铺开。
# 能力缺失时**先装再判**（契约：工具缺失先装再判）：缺了不装就判红，会把
# 「仓里有包但默认没装」误报成打包缺口。
# 红 = 「装也装不上 / 装了也没有」= 真缺口，不允许改成「取不到就通过」。
# 失败消息必须带 install_rc、安装输出末 3 行、`dnf list --available selinux-policy`
# 原文前 5 行与本地事实，用来区分「仓里没有该包」「装了仍不可用」。
# 反例自测（另用临时 harness 跑，不入库）：装包失败或装完能力仍缺失时必须转红；
# 已装 / 装完可用时必须转绿。

# rpm 查询封装：rc 与输出都落盘，调用方只接 rc。
function rpm_whatprovides() {
    local query="$1"
    local out_file="$2"
    timeout 60 rpm -q --whatprovides "${query}" >"${out_file}" 2>&1
}

# 单一判定：策略能力存在 = 有包提供 selinux-policy，或机制配置文件存在。
# 两个入参都是运行期取值，函数返回 0=具备 / 1=缺失。
function selinux_policy_present() {
    local whatprovides_rc="$1"
    local config_path="$2"
    [ "${whatprovides_rc}" -eq 0 ] && return 0
    [ -n "${config_path}" ] && [ -e "${config_path}" ] && return 0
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

    # 事实 1：哪个包提供 selinux-policy 这个能力。
    rpm_whatprovides "selinux-policy" "${TEST_DIR}/whatprovides.out"
    whatprovides_rc=$?
    whatprovides_out=$(tr '\n' '|' <"${TEST_DIR}/whatprovides.out" | head -c 300)
    LOG_INFO "fact1 rpm -q --whatprovides selinux-policy rc=${whatprovides_rc} 输出='${whatprovides_out}'"

    # 事实 2：SELinux 机制文件与目录属性。
    timeout 10 ls -ld /etc/selinux /etc/selinux/config >"${TEST_DIR}/etc_selinux.out" 2>&1
    ls_rc=$?
    ls_out=$(tr '\n' '|' <"${TEST_DIR}/etc_selinux.out" | head -c 400)
    LOG_INFO "fact2 ls -ld /etc/selinux /etc/selinux/config rc=${ls_rc} 输出='${ls_out}'"

    # 事实 3：运行期强制模式（命令不存在则记 <无>）。
    if command -v getenforce >/dev/null 2>&1; then
        enforce=$(timeout 30 getenforce 2>&1 | head -n 1)
    else
        enforce="<无>"
    fi
    LOG_INFO "fact3 getenforce='${enforce}'"

    # 事实 4：判定用到的文件路径。
    config_path=""
    [ -e /etc/selinux/config ] && config_path="/etc/selinux/config"
    LOG_INFO "fact4 判定用 config 路径='${config_path:-<无>}'"

    # 证据：库在、策略包缺 —— 用来证明不是整条 SELinux 打包线都缺失。
    timeout 30 rpm -q libselinux >"${TEST_DIR}/libselinux.out" 2>&1
    libselinux_rc=$?
    libselinux_out=$(tr '\n' '|' <"${TEST_DIR}/libselinux.out" | head -c 300)

    result=1
    if selinux_policy_present "${whatprovides_rc}" "${config_path}"; then
        result=0
    fi
    LOG_INFO "首次判定: result=${result} (0=具备, 1=缺失)"

    # 能力缺失先装再判。DNF_INSTALL 内部 exit 1/255，必须放子 shell；输出落盘
    # 以便把安装输出末 3 行写进失败消息。装完不卸载（见 post_test 注释）。
    install_rc="<未尝试>"
    install_out="<未尝试>"
    if [ "${result}" -ne 0 ]; then
        install_rc=0
        ( DNF_INSTALL "selinux-policy" >"${TEST_DIR}/install.log" 2>&1 ) || install_rc=$?
        install_out=$(tail -n 3 "${TEST_DIR}/install.log" 2>/dev/null | tr '\n' '|' | head -c 400)
        LOG_INFO "安装尝试: DNF_INSTALL selinux-policy rc=${install_rc} 输出末 3 行='${install_out}'"

        # 装完重新取证再判，判定口径与首次一致。
        rpm_whatprovides "selinux-policy" "${TEST_DIR}/whatprovides.out"
        whatprovides_rc=$?
        whatprovides_out=$(tr '\n' '|' <"${TEST_DIR}/whatprovides.out" | head -c 300)
        config_path=""
        [ -e /etc/selinux/config ] && config_path="/etc/selinux/config"
        result=1
        if selinux_policy_present "${whatprovides_rc}" "${config_path}"; then
            result=0
        fi
        LOG_INFO "安装后判定: whatprovides rc=${whatprovides_rc} 输出='${whatprovides_out}' config='${config_path:-<无>}' result=${result}"
    fi

    # 证据：仓里到底有没有这个包（安装尝试之后再取，反映最终状态）。
    timeout 60 dnf list --available selinux-policy >"${TEST_DIR}/dnf_list.out" 2>&1
    dnf_list_rc=$?
    dnf_list_out=$(head -n 5 "${TEST_DIR}/dnf_list.out" | tr '\n' '|' | head -c 600)

    LOG_INFO "判定结果: result=${result} (0=具备, 1=缺失)"

    echo "object=selinux-policy-capability expected=available actual-whatprovides-rc=${whatprovides_rc} actual-config='${config_path:-<无>}' actual-getenforce='${enforce}' install-rc=${install_rc} result=${result}" \
        >"${TEST_DIR}/evidence.log"

    CHECK_RESULT "${result}" 0 0 "期望发行版具备 SELinux 策略能力 (rpm -q --whatprovides selinux-policy rc=0 或 /etc/selinux/config 存在), 实测 result=${result} (1=缺失); 事实: rpm -q --whatprovides selinux-policy rc=${whatprovides_rc} 输出='${whatprovides_out}'; ls -ld /etc/selinux /etc/selinux/config rc=${ls_rc} 输出='${ls_out}'; getenforce='${enforce}'; 安装: DNF_INSTALL selinux-policy install_rc=${install_rc} 输出末 3 行='${install_out}'; 证据: rpm -q libselinux rc=${libselinux_rc} 输出='${libselinux_out}'; dnf list --available selinux-policy rc=${dnf_list_rc} 原文前 5 行: ${dnf_list_out}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 只清临时目录，不卸载本次装进来的包：卸载 selinux-policy 会改动被测系统的
    # 安全基线（策略文件、SELinux 状态），破坏程度大于用例收益；保留它也正是
    # 「能力可用」的证据。其余由 pre_test 创建、post_test 删除的临时物只在本目录。
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
