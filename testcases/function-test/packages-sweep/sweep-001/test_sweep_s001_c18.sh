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
# @Desc      :   包完整性扇扫 sweep-001 第 18 例：覆盖 18 个包（cloudpods-cli cloudpods-operator clzip colord-gtk composefs compsize config console-setup continuity convmv cpio-mt cpp cppunit cpuinfo cracklib-dicts crash createrepo_c csmith），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 33 项，unit 0 项）；时间预算 300~480s，本例预估 307s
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
    pkgsweep_package cloudpods-cli \
        bin:/usr/bin/climc
    pkgsweep_package cloudpods-operator \
        bin:/usr/bin/onecloud-controller-manager
    pkgsweep_package clzip \
        bin:/usr/bin/clzip
    pkgsweep_package colord-gtk \
        bin:/usr/bin/cd-convert
    pkgsweep_package composefs \
        bin:/usr/bin/composefs-info \
        bin:/usr/bin/mkcomposefs \
        bin:/usr/bin/mount.composefs
    pkgsweep_package compsize \
        bin:/usr/bin/compsize
    pkgsweep_package config \
        bin:/usr/bin/config.guess \
        bin:/usr/bin/config.sub
    pkgsweep_package console-setup \
        bin:/usr/bin/ckbcomp \
        bin:/usr/bin/setupcon
    pkgsweep_package continuity \
        bin:/usr/bin/continuity
    pkgsweep_package convmv \
        bin:/usr/bin/convmv
    pkgsweep_package cpio-mt \
        bin:/usr/bin/gnumt \
        bin:/usr/bin/mt
    pkgsweep_package cpp \
        bin:/usr/bin/cpp
    pkgsweep_package cppunit \
        bin:/usr/bin/DllPlugInTester
    pkgsweep_package cpuinfo \
        bin:/usr/bin/cache-info \
        bin:/usr/bin/cpu-info \
        bin:/usr/bin/isa-info
    pkgsweep_package cracklib-dicts \
        bin:/usr/bin/mkdict
    pkgsweep_package crash \
        bin:/usr/bin/crash
    pkgsweep_package createrepo_c \
        bin:/usr/bin/createrepo \
        bin:/usr/bin/createrepo_c \
        bin:/usr/bin/mergerepo \
        bin:/usr/bin/mergerepo_c \
        bin:/usr/bin/modifyrepo \
        bin:/usr/bin/modifyrepo_c \
        bin:/usr/bin/sqliterepo_c
    pkgsweep_package csmith \
        bin:/usr/bin/compiler_test.pl \
        bin:/usr/bin/csmith \
        bin:/usr/bin/launchn.pl
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
