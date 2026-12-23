#!/usr/bin/bash

# Copyright (c) 2026 openRuyi test team. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
# You may obtain a copy of Mulan PSL v2 at:
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Desc   : 只读取证：perf 的来源包、声明依赖、libdebuginfod.so.1 是否被装上
#           所有读数以 DIAGPERF 前缀打印，一行一个 key=value
# #############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "linux-tools"
    LOG_INFO "End of environmental preparation!"
}

function diag() {
    echo "DIAGPERF key=$1 value=$2"
}

function run_test() {
    LOG_INFO "Start diagnostics."

    if command -v perf >/dev/null 2>&1; then
        diag perf_path "$(command -v perf)"
    else
        diag perf_path ABSENT
    fi

    # perf 是哪个包提供的（虚拟 provide 与二进制来源都印出来）
    diag whatprovides_perf "$(rpm -q --whatprovides perf 2>&1 | head -n1)"
    diag rpm_q_perf "$(rpm -q perf 2>&1 | head -n1)"

    # 声明依赖：linux-tools 是否写了 libdebuginfod.so.1
    req="$(rpm -qR linux-tools 2>&1 | grep -i debuginfod | tr '\n' ' ')"
    diag linux_tools_debuginfod_requires "${req:-NONE}"

    # 实际落地的包与文件
    diag rpm_q_linux_tools "$(rpm -q linux-tools 2>&1 | head -n1)"
    diag rpm_q_libdebuginfod_dummy "$(rpm -q libdebuginfod-dummy 2>&1 | head -n1)"
    diag whatprovides_soname "$(rpm -q --whatprovides 'libdebuginfod.so.1()(64bit)' 2>&1 | head -n1)"
    if ls /usr/lib64/libdebuginfod.so.1* >/dev/null 2>&1; then
        diag soname_files "$(ls -l /usr/lib64/libdebuginfod.so.1* 2>&1 | tr '\n' '|')"
    else
        diag soname_files ABSENT
    fi

    # 真实可用性：三个入口各跑一次，rc 与首行原文
    out="$(perf list 2>&1)"; rc=$?
    diag perf_list_rc "$rc"
    diag perf_list_head "$(printf '%s' "$out" | head -n1 | cut -c1-120)"

    out="$(timeout -k 15 1 perf record 2>&1)"; rc=$?
    diag perf_record_rc "$rc"
    diag perf_record_head "$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-200)"

    LOG_INFO "Finish diagnostics."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    rm -rf perf.data /tmp/perf.log
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main $@
