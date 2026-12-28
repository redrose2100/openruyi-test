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
# @Desc      :   包完整性扇扫 sweep-001 第 13 例：覆盖 12 个包（xinetd ypserv Aflplusplus Aflplusplus-clang acpica agg aha aide alertmanager aom appstream-glib appstream-glib-builder），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 12（bin 51 项，unit 4 项）；时间预算 300~480s，本例预估 306s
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
    pkgsweep_package xinetd \
        bin:/usr/bin/itox \
        bin:/usr/bin/xconv.pl \
        bin:/usr/bin/xinetd \
        unit:/usr/lib/systemd/system/xinetd.service
    pkgsweep_package ypserv \
        bin:/usr/bin/rpc.yppasswdd \
        bin:/usr/bin/rpc.ypxfrd \
        bin:/usr/bin/yppush \
        bin:/usr/bin/ypserv \
        unit:/usr/lib/systemd/system/yppasswdd.service \
        unit:/usr/lib/systemd/system/ypserv.service \
        unit:/usr/lib/systemd/system/ypxfrd.service
    pkgsweep_package Aflplusplus \
        bin:/usr/bin/afl-addseeds \
        bin:/usr/bin/afl-analyze \
        bin:/usr/bin/afl-c++ \
        bin:/usr/bin/afl-cc \
        bin:/usr/bin/afl-cmin \
        bin:/usr/bin/afl-cmin.awk \
        bin:/usr/bin/afl-cmin.bash \
        bin:/usr/bin/afl-cmin.py \
        bin:/usr/bin/afl-fuzz \
        bin:/usr/bin/afl-g++-fast \
        bin:/usr/bin/afl-gcc-fast \
        bin:/usr/bin/afl-gotcpu \
        bin:/usr/bin/afl-health \
        bin:/usr/bin/afl-persistent-config \
        bin:/usr/bin/afl-plot \
        bin:/usr/bin/afl-showmap \
        bin:/usr/bin/afl-system-config \
        bin:/usr/bin/afl-tmin \
        bin:/usr/bin/afl-whatsup
    pkgsweep_package Aflplusplus-clang \
        bin:/usr/bin/afl-clang-fast \
        bin:/usr/bin/afl-clang-fast++ \
        bin:/usr/bin/afl-clang-lto \
        bin:/usr/bin/afl-clang-lto++ \
        bin:/usr/bin/afl-ld-lto \
        bin:/usr/bin/afl-lto \
        bin:/usr/bin/afl-lto++
    pkgsweep_package acpica \
        bin:/usr/bin/acpibin \
        bin:/usr/bin/acpidump \
        bin:/usr/bin/acpiexamples \
        bin:/usr/bin/acpiexec \
        bin:/usr/bin/acpihelp \
        bin:/usr/bin/acpisrc \
        bin:/usr/bin/acpixtract \
        bin:/usr/bin/iasl
    pkgsweep_package agg \
        bin:/usr/bin/agg
    pkgsweep_package aha \
        bin:/usr/bin/aha
    pkgsweep_package aide \
        bin:/usr/bin/aide
    pkgsweep_package alertmanager \
        bin:/usr/bin/alertmanager \
        bin:/usr/bin/amtool
    pkgsweep_package aom \
        bin:/usr/bin/aomdec \
        bin:/usr/bin/aomenc
    pkgsweep_package appstream-glib \
        bin:/usr/bin/appstream-compose \
        bin:/usr/bin/appstream-util
    pkgsweep_package appstream-glib-builder \
        bin:/usr/bin/appstream-builder
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
