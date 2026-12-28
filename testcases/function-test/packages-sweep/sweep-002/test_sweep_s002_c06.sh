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
# @Desc      :   包完整性扇扫 sweep-002 第 6 例：覆盖 18 个包（hipfft-test hipify hiprand-test hipsparse-benchmark htop humanlog hwinfo i2c-tools i2c-tools-perl i3 ibus ibus-setup ima-evm-utils imagemagick indent inetutils intltool iotop），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 69 项，unit 0 项）；时间预算 300~480s，本例预估 303s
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
    pkgsweep_package hipfft-test \
        bin:/usr/bin/hipfft-test
    pkgsweep_package hipify \
        bin:/usr/bin/hipify-clang \
        bin:/usr/bin/hipify-perl
    pkgsweep_package hiprand-test \
        bin:/usr/bin/test_hiprand_api \
        bin:/usr/bin/test_hiprand_cpp_wrapper \
        bin:/usr/bin/test_hiprand_kernel \
        bin:/usr/bin/test_hiprand_linkage
    pkgsweep_package hipsparse-benchmark \
        bin:/usr/bin/hipsparse-bench
    pkgsweep_package htop \
        bin:/usr/bin/htop
    pkgsweep_package humanlog \
        bin:/usr/bin/humanlog
    pkgsweep_package hwinfo \
        bin:/usr/bin/check_hd \
        bin:/usr/bin/convert_hd \
        bin:/usr/bin/getsysinfo \
        bin:/usr/bin/hwinfo \
        bin:/usr/bin/mk_isdnhwdb
    pkgsweep_package i2c-tools \
        bin:/usr/bin/eeprog \
        bin:/usr/bin/i2cdetect \
        bin:/usr/bin/i2cdump \
        bin:/usr/bin/i2cget \
        bin:/usr/bin/i2cset \
        bin:/usr/bin/i2ctransfer
    pkgsweep_package i2c-tools-perl \
        bin:/usr/bin/decode-dimms \
        bin:/usr/bin/decode-vaio \
        bin:/usr/bin/i2c-stub-from-dump
    pkgsweep_package i3 \
        bin:/usr/bin/i3 \
        bin:/usr/bin/i3-config-wizard \
        bin:/usr/bin/i3-dmenu-desktop \
        bin:/usr/bin/i3-dump-log \
        bin:/usr/bin/i3-input \
        bin:/usr/bin/i3-migrate-config-to-v4 \
        bin:/usr/bin/i3-msg \
        bin:/usr/bin/i3-nagbar \
        bin:/usr/bin/i3-save-tree \
        bin:/usr/bin/i3-sensible-editor \
        bin:/usr/bin/i3-sensible-pager \
        bin:/usr/bin/i3-sensible-terminal \
        bin:/usr/bin/i3-with-shmlog \
        bin:/usr/bin/i3bar
    pkgsweep_package ibus \
        bin:/usr/bin/ibus \
        bin:/usr/bin/ibus-daemon
    pkgsweep_package ibus-setup \
        bin:/usr/bin/ibus-setup
    pkgsweep_package ima-evm-utils \
        bin:/usr/bin/evmctl
    pkgsweep_package imagemagick \
        bin:/usr/bin/animate \
        bin:/usr/bin/compare \
        bin:/usr/bin/composite \
        bin:/usr/bin/conjure \
        bin:/usr/bin/convert \
        bin:/usr/bin/display \
        bin:/usr/bin/identify \
        bin:/usr/bin/import \
        bin:/usr/bin/magick \
        bin:/usr/bin/magick-script \
        bin:/usr/bin/mogrify \
        bin:/usr/bin/montage \
        bin:/usr/bin/stream
    pkgsweep_package indent \
        bin:/usr/bin/indent
    pkgsweep_package inetutils \
        bin:/usr/bin/ifconfig \
        bin:/usr/bin/logger \
        bin:/usr/bin/rcp \
        bin:/usr/bin/rexec \
        bin:/usr/bin/rlogin \
        bin:/usr/bin/rsh \
        bin:/usr/bin/telnet
    pkgsweep_package intltool \
        bin:/usr/bin/intltool-extract \
        bin:/usr/bin/intltool-merge \
        bin:/usr/bin/intltool-prepare \
        bin:/usr/bin/intltool-update \
        bin:/usr/bin/intltoolize
    pkgsweep_package iotop \
        bin:/usr/bin/iotop
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
