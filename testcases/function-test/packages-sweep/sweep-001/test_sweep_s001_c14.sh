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
# @Desc      :   包完整性扇扫 sweep-001 第 14 例：覆盖 19 个包（argon2 asciinema asn1c aspell async-profiler atf audiofile augeas authselect autoconf avahi-autoipd baloo-widgets bat bcc-lua bdfresize bdftopcf beakerlib bison black-hole-solver），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 19（bin 50 项，unit 0 项）；时间预算 300~480s，本例预估 316s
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
    pkgsweep_package argon2 \
        bin:/usr/bin/argon2
    pkgsweep_package asciinema \
        bin:/usr/bin/asciinema
    pkgsweep_package asn1c \
        bin:/usr/bin/asn1c \
        bin:/usr/bin/crfc2asn1.pl \
        bin:/usr/bin/enber \
        bin:/usr/bin/unber
    pkgsweep_package aspell \
        bin:/usr/bin/aspell \
        bin:/usr/bin/aspell-import \
        bin:/usr/bin/ispell \
        bin:/usr/bin/precat \
        bin:/usr/bin/preunzip \
        bin:/usr/bin/prezip \
        bin:/usr/bin/prezip-bin \
        bin:/usr/bin/run-with-aspell \
        bin:/usr/bin/spell \
        bin:/usr/bin/word-list-compress
    pkgsweep_package async-profiler \
        bin:/usr/bin/asprof \
        bin:/usr/bin/jfrconv
    pkgsweep_package atf \
        bin:/usr/bin/atf-sh
    pkgsweep_package audiofile \
        bin:/usr/bin/sfconvert \
        bin:/usr/bin/sfinfo
    pkgsweep_package augeas \
        bin:/usr/bin/augmatch \
        bin:/usr/bin/augparse \
        bin:/usr/bin/augprint \
        bin:/usr/bin/augtool \
        bin:/usr/bin/fadot
    pkgsweep_package authselect \
        bin:/usr/bin/authselect
    pkgsweep_package autoconf \
        bin:/usr/bin/autoconf \
        bin:/usr/bin/autoheader \
        bin:/usr/bin/autom4te \
        bin:/usr/bin/autoreconf \
        bin:/usr/bin/autoscan \
        bin:/usr/bin/autoupdate \
        bin:/usr/bin/ifnames
    pkgsweep_package avahi-autoipd \
        bin:/usr/bin/avahi-autoipd
    pkgsweep_package baloo-widgets \
        bin:/usr/bin/baloo_filemetadata_temp_extractor
    pkgsweep_package bat \
        bin:/usr/bin/bat
    pkgsweep_package bcc-lua \
        bin:/usr/bin/bcc-lua
    pkgsweep_package bdfresize \
        bin:/usr/bin/bdfresize
    pkgsweep_package bdftopcf \
        bin:/usr/bin/bdftopcf
    pkgsweep_package beakerlib \
        bin:/usr/bin/beakerlib-deja-summarize \
        bin:/usr/bin/beakerlib-journalcmp \
        bin:/usr/bin/beakerlib-journalling \
        bin:/usr/bin/beakerlib-lsb_release \
        bin:/usr/bin/beakerlib-rlMemAvg \
        bin:/usr/bin/beakerlib-rlMemPeak \
        bin:/usr/bin/beakerlib-testwatcher
    pkgsweep_package bison \
        bin:/usr/bin/bison \
        bin:/usr/bin/yacc
    pkgsweep_package black-hole-solver \
        bin:/usr/bin/black-hole-solve
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
