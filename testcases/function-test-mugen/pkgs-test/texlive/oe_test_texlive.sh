#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   wulei
# @Contact   :   wulei@uniontech.com
# @Date      :   2023/07.10
# @License   :   Mulan PSL v2
# @Desc      :   texlive functional testing
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

# 预算依据（task 227 / 2026-12-23 的 oe_test_texlive.log）：22:45:07 开始 `dnf install
# texlive`，23:06:09 才结束（21 分钟）；随后 texlive-texmf 装到第 8 分钟时被默认 30 分钟
# 预算的 SIGTERM 打断，run_test 一次都没跑到。两个包是串行安装，再叠加 latex/pdftex
# 编译，30 分钟必然不够。本套只有这 1 例，抬到 60 分钟后套内总时长仍远小于 6h。
EXECUTE_T="60m"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "texlive"
    # texlive.spec:111 只有 Recommends: texlive-texmf，install_weak_deps=False 时不会装，
    # 导致 /etc/texmf/web2c/texmf.cnf 与 mktexfmt 都缺失；这里显式补装。
    DNF_INSTALL "texlive-texmf"
    LOG_INFO "texmf.cnf: $(rpm -qf /etc/texmf/web2c/texmf.cnf 2>&1)"
    LOG_INFO "mktexfmt: $(command -v mktexfmt || echo missing)"
    LOG_INFO "kpathsea: $(kpathsea --version 2>&1 | head -1)"
    LOG_INFO "Finish preparing the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    rpm -qa | grep texlive
    CHECK_RESULT $? 0 0 "Texlive installation failed"
    # latex/pdftex 在缺文件、缺宏包时会转成交互式提问并读 stdin，日志里就是零输出挂住；
    # stdin 接 /dev/null，单条命令限时 300s，卡住就判红而不是吃光用例预算。
    tex_rc=0
    timeout 300 latex sample2e.tex </dev/null || tex_rc=$?
    [ "${tex_rc}" -eq 124 ] && LOG_ERROR "latex did not finish within 300s and was killed"
    CHECK_RESULT "${tex_rc}" 0 0 "Command execution failed"
    test -f sample2e.aux && test -f sample2e.dvi && test -f sample2e.log
    CHECK_RESULT $? 0 0 "File generation failed"
    tex_rc=0
    timeout 300 pdftex sample2e.tex << EOF || tex_rc=$?
R
EOF
    [ "${tex_rc}" -eq 124 ] && LOG_ERROR "pdftex did not finish within 300s and was killed"
    CHECK_RESULT "${tex_rc}" 0 0 "Command execution failed"
    test -f sample2e.pdf
    CHECK_RESULT $? 0 0 "File generation failed"
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf sample2e.tex sample2e.aux sample2e.dvi sample2e.log sample2e.pdf
    DNF_REMOVE "$@"
    LOG_INFO "Finish restoring the test environment."
}

main "$@"


