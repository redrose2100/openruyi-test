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
# @Desc      :   包完整性扇扫 sweep-003 第 10 例：覆盖 19 个包（stress-ng subid supertuxkart sway swaybg swayidle swaylock swig swtpm symlinks sysbench sysfsutils systemd-cryptsetup systemd-dissect systemd-repart systemd-ukify systemtap systemtap-client systemtap-sdt-dtrace），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 19（bin 35 项，unit 0 项）；时间预算 300~480s，本例预估 313s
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
    pkgsweep_package stress-ng \
        bin:/usr/bin/stress-ng
    pkgsweep_package subid \
        bin:/usr/bin/getsubids
    pkgsweep_package supertuxkart \
        bin:/usr/bin/supertuxkart
    pkgsweep_package sway \
        bin:/usr/bin/sway \
        bin:/usr/bin/swaybar \
        bin:/usr/bin/swaymsg \
        bin:/usr/bin/swaynag
    pkgsweep_package swaybg \
        bin:/usr/bin/swaybg
    pkgsweep_package swayidle \
        bin:/usr/bin/swayidle
    pkgsweep_package swaylock \
        bin:/usr/bin/swaylock
    pkgsweep_package swig \
        bin:/usr/bin/swig
    pkgsweep_package swtpm \
        bin:/usr/bin/swtpm \
        bin:/usr/bin/swtpm_bios \
        bin:/usr/bin/swtpm_cert \
        bin:/usr/bin/swtpm_ioctl \
        bin:/usr/bin/swtpm_localca \
        bin:/usr/bin/swtpm_setup
    pkgsweep_package symlinks \
        bin:/usr/bin/symlinks
    pkgsweep_package sysbench \
        bin:/usr/bin/sysbench
    pkgsweep_package sysfsutils \
        bin:/usr/bin/systool
    pkgsweep_package systemd-cryptsetup \
        bin:/usr/bin/systemd-cryptenroll \
        bin:/usr/bin/systemd-cryptsetup
    pkgsweep_package systemd-dissect \
        bin:/usr/bin/mount.ddi \
        bin:/usr/bin/mount.mstack \
        bin:/usr/bin/systemd-dissect \
        bin:/usr/bin/systemd-mstack
    pkgsweep_package systemd-repart \
        bin:/usr/bin/systemd-repart
    pkgsweep_package systemd-ukify \
        bin:/usr/bin/ukify
    pkgsweep_package systemtap \
        bin:/usr/bin/stap-jupyter-container \
        bin:/usr/bin/stap-jupyter-install \
        bin:/usr/bin/systemtap-service
    pkgsweep_package systemtap-client \
        bin:/usr/bin/stap \
        bin:/usr/bin/stap-prep \
        bin:/usr/bin/stap-report
    pkgsweep_package systemtap-sdt-dtrace \
        bin:/usr/bin/dtrace
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
