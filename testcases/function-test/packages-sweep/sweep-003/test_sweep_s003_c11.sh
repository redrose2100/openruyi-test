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
# @Desc      :   包完整性扇扫 sweep-003 第 11 例：覆盖 17 个包（systemtap-server tcsh tdb-tools texlive-binextra texlive-fontutils texlive-langjapanese tidy-html5 timeshift tini tinysparql tio tmux traceroute tre trinity ttfautohint tunctl），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 17（bin 40 项，unit 0 项）；时间预算 300~480s，本例预估 308s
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
    pkgsweep_package systemtap-server \
        bin:/usr/bin/stap-server
    pkgsweep_package tcsh \
        bin:/usr/bin/csh \
        bin:/usr/bin/tcsh
    pkgsweep_package tdb-tools \
        bin:/usr/bin/tdbbackup \
        bin:/usr/bin/tdbdump \
        bin:/usr/bin/tdbrestore \
        bin:/usr/bin/tdbtool
    pkgsweep_package texlive-binextra \
        bin:/usr/bin/allcm \
        bin:/usr/bin/allec \
        bin:/usr/bin/cllualatex \
        bin:/usr/bin/cluttex \
        bin:/usr/bin/clxelatex \
        bin:/usr/bin/kpsepath \
        bin:/usr/bin/kpsetool \
        bin:/usr/bin/kpsewhere \
        bin:/usr/bin/kpsexpand \
        bin:/usr/bin/latexdef \
        bin:/usr/bin/pdfcrop \
        bin:/usr/bin/rpdfcrop \
        bin:/usr/bin/texdef
    pkgsweep_package texlive-fontutils \
        bin:/usr/bin/epstopdf \
        bin:/usr/bin/repstopdf
    pkgsweep_package texlive-langjapanese \
        bin:/usr/bin/kanji-config-updmap \
        bin:/usr/bin/kanji-config-updmap-sys \
        bin:/usr/bin/kanji-config-updmap-user
    pkgsweep_package tidy-html5 \
        bin:/usr/bin/tidy
    pkgsweep_package timeshift \
        bin:/usr/bin/timeshift \
        bin:/usr/bin/timeshift-gtk \
        bin:/usr/bin/timeshift-launcher
    pkgsweep_package tini \
        bin:/usr/bin/tini
    pkgsweep_package tinysparql \
        bin:/usr/bin/tinysparql
    pkgsweep_package tio \
        bin:/usr/bin/tio
    pkgsweep_package tmux \
        bin:/usr/bin/tmux
    pkgsweep_package traceroute \
        bin:/usr/bin/tcptraceroute \
        bin:/usr/bin/traceroute \
        bin:/usr/bin/traceroute6
    pkgsweep_package tre \
        bin:/usr/bin/agrep
    pkgsweep_package trinity \
        bin:/usr/bin/trinity
    pkgsweep_package ttfautohint \
        bin:/usr/bin/ttfautohint
    pkgsweep_package tunctl \
        bin:/usr/bin/tunctl
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
