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
# @Desc      :   包完整性扇扫 sweep-003 第 12 例：覆盖 18 个包（twolame u-boot-tools uchardet udpcast ulogd unifont union universal-ctags unixODBC unrar unrar-free usermode uwsgi vala valgrind valgrind-gdb vapoursynth vdo），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 83 项，unit 0 项）；时间预算 300~480s，本例预估 307s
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
    pkgsweep_package twolame \
        bin:/usr/bin/twolame
    pkgsweep_package u-boot-tools \
        bin:/usr/bin/dumpimage \
        bin:/usr/bin/fdtgrep \
        bin:/usr/bin/mkeficapsule \
        bin:/usr/bin/mkenvimage \
        bin:/usr/bin/mkimage
    pkgsweep_package uchardet \
        bin:/usr/bin/uchardet
    pkgsweep_package udpcast \
        bin:/usr/bin/udp-receiver \
        bin:/usr/bin/udp-sender
    pkgsweep_package ulogd \
        bin:/usr/bin/ulogd
    pkgsweep_package unifont \
        bin:/usr/bin/bdfimplode \
        bin:/usr/bin/hex2bdf \
        bin:/usr/bin/hex2otf \
        bin:/usr/bin/hex2sfd \
        bin:/usr/bin/hexbraille \
        bin:/usr/bin/hexdraw \
        bin:/usr/bin/hexkinya \
        bin:/usr/bin/hexmerge \
        bin:/usr/bin/johab2syllables \
        bin:/usr/bin/johab2ucs2 \
        bin:/usr/bin/unibdf2hex \
        bin:/usr/bin/unibmp2hex \
        bin:/usr/bin/unibmpbump \
        bin:/usr/bin/unicoverage \
        bin:/usr/bin/unidup \
        bin:/usr/bin/unifont-viewer \
        bin:/usr/bin/unifont1per \
        bin:/usr/bin/unifontchojung \
        bin:/usr/bin/unifontksx \
        bin:/usr/bin/unifontpic \
        bin:/usr/bin/unigen-hangul \
        bin:/usr/bin/unigencircles \
        bin:/usr/bin/unigenwidth \
        bin:/usr/bin/unihex2bmp \
        bin:/usr/bin/unihex2png \
        bin:/usr/bin/unihexfill \
        bin:/usr/bin/unihexgen \
        bin:/usr/bin/unihexpose \
        bin:/usr/bin/unihexrotate \
        bin:/usr/bin/unijohab2html \
        bin:/usr/bin/unipagecount \
        bin:/usr/bin/unipng2hex
    pkgsweep_package union \
        bin:/usr/bin/union-ruleinspector \
        bin:/usr/bin/union-styletool
    pkgsweep_package universal-ctags \
        bin:/usr/bin/ctags \
        bin:/usr/bin/optscript \
        bin:/usr/bin/readtags \
        bin:/usr/bin/universal-ctags
    pkgsweep_package unixODBC \
        bin:/usr/bin/dltest \
        bin:/usr/bin/isql \
        bin:/usr/bin/iusql \
        bin:/usr/bin/odbc_config \
        bin:/usr/bin/odbcinst \
        bin:/usr/bin/slencheck
    pkgsweep_package unrar \
        bin:/usr/bin/unrar
    pkgsweep_package unrar-free \
        bin:/usr/bin/unrar-free
    pkgsweep_package usermode \
        bin:/usr/bin/consolehelper \
        bin:/usr/bin/userhelper
    pkgsweep_package uwsgi \
        bin:/usr/bin/uwsgi
    pkgsweep_package vala \
        bin:/usr/bin/vala \
        bin:/usr/bin/vala-0.56 \
        bin:/usr/bin/vala-gen-introspect \
        bin:/usr/bin/vala-gen-introspect-0.56 \
        bin:/usr/bin/valac \
        bin:/usr/bin/valac-0.56 \
        bin:/usr/bin/vapigen \
        bin:/usr/bin/vapigen-0.56
    pkgsweep_package valgrind \
        bin:/usr/bin/callgrind_annotate \
        bin:/usr/bin/callgrind_control \
        bin:/usr/bin/cg_annotate \
        bin:/usr/bin/cg_diff \
        bin:/usr/bin/cg_merge \
        bin:/usr/bin/ms_print \
        bin:/usr/bin/valgrind
    pkgsweep_package valgrind-gdb \
        bin:/usr/bin/valgrind-di-server \
        bin:/usr/bin/valgrind-listener \
        bin:/usr/bin/vgdb \
        bin:/usr/bin/vgstack
    pkgsweep_package vapoursynth \
        bin:/usr/bin/vspipe
    pkgsweep_package vdo \
        bin:/usr/bin/vdocalculatesize \
        bin:/usr/bin/vdoforcerebuild \
        bin:/usr/bin/vdoformat \
        bin:/usr/bin/vdostats
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
