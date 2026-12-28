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
# @Desc      :   包完整性扇扫 sweep-001 第 3 例：覆盖 6 个包（dkms dropbear fcoe-utils gpm gpsd greetd），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 6（bin 29 项，unit 8 项）；时间预算 300~480s，本例预估 302s
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages-sweep/lib/pkgsweep.sh"

EXECUTE_T=600
# 本例是否含 systemd unit 检查：为 1 时 pkgsweep_init 先证 systemd 总线可用，
# 不可用就整例 exit 255（skip），避免把「容器里没有 systemd」记成「服务起不来」。
SWEEP_HAS_UNITS=1

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgsweep_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    pkgsweep_package dkms \
        bin:/usr/bin/dkms \
        unit:/usr/lib/systemd/system/dkms.service
    pkgsweep_package dropbear \
        bin:/usr/bin/dbclient \
        bin:/usr/bin/dropbear \
        bin:/usr/bin/dropbearconvert \
        bin:/usr/bin/dropbearkey \
        unit:/usr/lib/systemd/system/dropbear-keygen.service \
        unit:/usr/lib/systemd/system/dropbear.service
    pkgsweep_package fcoe-utils \
        bin:/usr/bin/fcnsq \
        bin:/usr/bin/fcoeadm \
        bin:/usr/bin/fcoemon \
        bin:/usr/bin/fcping \
        bin:/usr/bin/fcrls \
        bin:/usr/bin/fipvlan \
        unit:/usr/lib/systemd/system/fcoe.service
    pkgsweep_package gpm \
        bin:/usr/bin/disable-paste \
        bin:/usr/bin/display-buttons \
        bin:/usr/bin/display-coords \
        bin:/usr/bin/get-versions \
        bin:/usr/bin/gpm \
        bin:/usr/bin/gpm-root \
        bin:/usr/bin/hltest \
        bin:/usr/bin/mev \
        bin:/usr/bin/mouse-test \
        unit:/usr/lib/systemd/system/gpm.service
    pkgsweep_package gpsd \
        bin:/usr/bin/gpsctl \
        bin:/usr/bin/gpsd \
        bin:/usr/bin/gpsdctl \
        bin:/usr/bin/gpsinit \
        bin:/usr/bin/gpsmon \
        bin:/usr/bin/ntpshmmon \
        bin:/usr/bin/ppscheck \
        unit:/usr/lib/systemd/system/gpsd.service \
        unit:/usr/lib/systemd/system/gpsdctl@.service
    pkgsweep_package greetd \
        bin:/usr/bin/agreety \
        bin:/usr/bin/greetd \
        unit:/usr/lib/systemd/system/greetd.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
