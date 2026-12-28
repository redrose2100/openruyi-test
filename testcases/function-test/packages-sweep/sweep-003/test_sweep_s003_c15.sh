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
# @License   :   Mulan PSL v2
# @Desc      :   包完整性扇扫 sweep-003 第 15 例：覆盖 19 个包（xorg-server-xephyr xorg-server-xnest xorg-server-xvfb xrdb yajl yarpgen yazi ydotool yunion-code-generator yunion-executor z3 zchunk zeromq zfp zip zopfli zoxide zsh zxcvbn-c），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 19（bin 33 项，unit 0 项）；时间预算 300~480s，本例预估 316s
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages-sweep/lib/pkgsweep.sh"

EXECUTE_T=600
# 本例是否含 systemd unit 检查：为 1 时 pkgsweep_init 先证 systemd 总线可用，
# 不可用就整例 exit 255（skip），避免把「容器里没有 systemd」记成「服务起不来」。
SWEEP_HAS_UNITS=0

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgsweep_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    pkgsweep_package xorg-server-xephyr \
        bin:/usr/bin/Xephyr
    pkgsweep_package xorg-server-xnest \
        bin:/usr/bin/Xnest
    pkgsweep_package xorg-server-xvfb \
        bin:/usr/bin/Xvfb
    pkgsweep_package xrdb \
        bin:/usr/bin/xrdb
    pkgsweep_package yajl \
        bin:/usr/bin/json_reformat \
        bin:/usr/bin/json_verify
    pkgsweep_package yarpgen \
        bin:/usr/bin/yarpgen
    pkgsweep_package yazi \
        bin:/usr/bin/ya \
        bin:/usr/bin/yazi
    pkgsweep_package ydotool \
        bin:/usr/bin/ydotool \
        bin:/usr/bin/ydotoold
    pkgsweep_package yunion-code-generator \
        bin:/usr/bin/model-api-gen \
        bin:/usr/bin/swagger-gen \
        bin:/usr/bin/swagger-serve
    pkgsweep_package yunion-executor \
        bin:/usr/bin/yunion-executor
    pkgsweep_package z3 \
        bin:/usr/bin/z3
    pkgsweep_package zchunk \
        bin:/usr/bin/unzck \
        bin:/usr/bin/zck \
        bin:/usr/bin/zck_delta_size \
        bin:/usr/bin/zck_gen_zdict \
        bin:/usr/bin/zck_read_header \
        bin:/usr/bin/zckdl
    pkgsweep_package zeromq \
        bin:/usr/bin/curve_keygen
    pkgsweep_package zfp \
        bin:/usr/bin/zfp
    pkgsweep_package zip \
        bin:/usr/bin/zip \
        bin:/usr/bin/zipcloak \
        bin:/usr/bin/zipnote \
        bin:/usr/bin/zipsplit
    pkgsweep_package zopfli \
        bin:/usr/bin/zopfli \
        bin:/usr/bin/zopflipng
    pkgsweep_package zoxide \
        bin:/usr/bin/zoxide
    pkgsweep_package zsh \
        bin:/usr/bin/zsh
    pkgsweep_package zxcvbn-c \
        bin:/usr/bin/zxcvbn-dictgen
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
