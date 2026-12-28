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
# @Desc      :   包完整性扇扫 sweep-002 第 7 例：覆盖 17 个包（iozone ipcalc iperf iptraf-ng iptstate isa-l-tools isomd5sum iw jasper java-17-openjdk java-17-openjdk-headless java-21-openjdk java-21-openjdk-headless java-25-openjdk java-latest-openjdk java-latest-openjdk-headless jbigkit），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 17（bin 37 项，unit 0 项）；时间预算 300~480s，本例预估 303s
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
    pkgsweep_package iozone \
        bin:/usr/bin/Generate_Graphs \
        bin:/usr/bin/fileop \
        bin:/usr/bin/gengnuplot.sh \
        bin:/usr/bin/gnu3d.dem \
        bin:/usr/bin/iozone \
        bin:/usr/bin/pit_server
    pkgsweep_package ipcalc \
        bin:/usr/bin/ipcalc
    pkgsweep_package iperf \
        bin:/usr/bin/iperf3
    pkgsweep_package iptraf-ng \
        bin:/usr/bin/iptraf-ng
    pkgsweep_package iptstate \
        bin:/usr/bin/iptstate
    pkgsweep_package isa-l-tools \
        bin:/usr/bin/igzip
    pkgsweep_package isomd5sum \
        bin:/usr/bin/checkisomd5 \
        bin:/usr/bin/implantisomd5
    pkgsweep_package iw \
        bin:/usr/bin/iw
    pkgsweep_package jasper \
        bin:/usr/bin/imgcmp \
        bin:/usr/bin/imginfo \
        bin:/usr/bin/jasper
    pkgsweep_package java-17-openjdk \
        bin:/usr/bin/jconsole
    pkgsweep_package java-17-openjdk-headless \
        bin:/usr/bin/java \
        bin:/usr/bin/jfr \
        bin:/usr/bin/keytool \
        bin:/usr/bin/rmiregistry
    pkgsweep_package java-21-openjdk \
        bin:/usr/bin/jconsole
    pkgsweep_package java-21-openjdk-headless \
        bin:/usr/bin/java \
        bin:/usr/bin/jfr \
        bin:/usr/bin/keytool \
        bin:/usr/bin/rmiregistry
    pkgsweep_package java-25-openjdk \
        bin:/usr/bin/jconsole
    pkgsweep_package java-latest-openjdk \
        bin:/usr/bin/jconsole
    pkgsweep_package java-latest-openjdk-headless \
        bin:/usr/bin/java \
        bin:/usr/bin/jfr \
        bin:/usr/bin/keytool \
        bin:/usr/bin/rmiregistry
    pkgsweep_package jbigkit \
        bin:/usr/bin/jbgtopbm \
        bin:/usr/bin/jbgtopbm85 \
        bin:/usr/bin/pbmtojbg \
        bin:/usr/bin/pbmtojbg85
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
