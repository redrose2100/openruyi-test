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
# @Desc      :   包完整性扇扫 sweep-002 第 8 例：覆盖 18 个包（jsonnet jxrlib kate kbd kde-cli-tools kdialog kernel-hardening-checker kes kexec-tools kf6-baloo-file kf6-baloo-tools kf6-kdbusaddons-tools kf6-kdoctools kinfocenter kiwi kmenuedit kmscube konqueror-plugins），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 74 项，unit 0 项）；时间预算 300~480s，本例预估 307s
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
    pkgsweep_package jsonnet \
        bin:/usr/bin/jsonnet \
        bin:/usr/bin/jsonnetfmt
    pkgsweep_package jxrlib \
        bin:/usr/bin/JxrDecApp \
        bin:/usr/bin/JxrEncApp
    pkgsweep_package kate \
        bin:/usr/bin/exec_inspect.sh \
        bin:/usr/bin/kate
    pkgsweep_package kbd \
        bin:/usr/bin/chvt \
        bin:/usr/bin/deallocvt \
        bin:/usr/bin/dumpkeys \
        bin:/usr/bin/fgconsole \
        bin:/usr/bin/getkeycodes \
        bin:/usr/bin/kbd_mode \
        bin:/usr/bin/kbdinfo \
        bin:/usr/bin/kbdrate \
        bin:/usr/bin/loadkeys \
        bin:/usr/bin/loadunimap \
        bin:/usr/bin/mapscrn \
        bin:/usr/bin/openvt \
        bin:/usr/bin/psfaddtable \
        bin:/usr/bin/psfgettable \
        bin:/usr/bin/psfstriptable \
        bin:/usr/bin/psfxtable \
        bin:/usr/bin/setfont \
        bin:/usr/bin/setkeycodes \
        bin:/usr/bin/setleds \
        bin:/usr/bin/setmetamode \
        bin:/usr/bin/setvtrgb \
        bin:/usr/bin/showconsolefont \
        bin:/usr/bin/showkey \
        bin:/usr/bin/unicode_start \
        bin:/usr/bin/unicode_stop \
        bin:/usr/bin/vlock
    pkgsweep_package kde-cli-tools \
        bin:/usr/bin/kbroadcastnotification \
        bin:/usr/bin/kde-inhibit \
        bin:/usr/bin/kde-open \
        bin:/usr/bin/kde-open5 \
        bin:/usr/bin/kdecp \
        bin:/usr/bin/kdecp5 \
        bin:/usr/bin/kdemv \
        bin:/usr/bin/kdemv5 \
        bin:/usr/bin/kdesu \
        bin:/usr/bin/keditfiletype \
        bin:/usr/bin/keditfiletype5 \
        bin:/usr/bin/kinfo \
        bin:/usr/bin/kioclient \
        bin:/usr/bin/kioclient5 \
        bin:/usr/bin/kmimetypefinder \
        bin:/usr/bin/kmimetypefinder5 \
        bin:/usr/bin/kstart \
        bin:/usr/bin/kstart5 \
        bin:/usr/bin/ksvgtopng \
        bin:/usr/bin/ksvgtopng5 \
        bin:/usr/bin/plasma-open-settings
    pkgsweep_package kdialog \
        bin:/usr/bin/kdialog \
        bin:/usr/bin/kdialog_progress_helper
    pkgsweep_package kernel-hardening-checker \
        bin:/usr/bin/kernel-hardening-checker
    pkgsweep_package kes \
        bin:/usr/bin/kes
    pkgsweep_package kexec-tools \
        bin:/usr/bin/kexec \
        bin:/usr/bin/vmcore-dmesg
    pkgsweep_package kf6-baloo-file \
        bin:/usr/bin/balooctl6
    pkgsweep_package kf6-baloo-tools \
        bin:/usr/bin/baloosearch6 \
        bin:/usr/bin/balooshow6
    pkgsweep_package kf6-kdbusaddons-tools \
        bin:/usr/bin/kquitapp6
    pkgsweep_package kf6-kdoctools \
        bin:/usr/bin/checkXML6 \
        bin:/usr/bin/meinproc6
    pkgsweep_package kinfocenter \
        bin:/usr/bin/kinfocenter
    pkgsweep_package kiwi \
        bin:/usr/bin/kiwi \
        bin:/usr/bin/kiwi-ng \
        bin:/usr/bin/kiwi-ng-3
    pkgsweep_package kmenuedit \
        bin:/usr/bin/kmenuedit
    pkgsweep_package kmscube \
        bin:/usr/bin/kmscube \
        bin:/usr/bin/texturator
    pkgsweep_package konqueror-plugins \
        bin:/usr/bin/fsview \
        bin:/usr/bin/kcreatewebarchive
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
