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
# @Desc      :   包完整性扇扫 sweep-002 第 1 例：覆盖 18 个包（enumer erofs-utils ethtool exempi expect eza f2fs-tools fakeroot falkon fastfetch fcitx5-chinese-addons fcitx5-configtool fcitx5-gtk fd fdupes fio firebird firecracker），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 69 项，unit 0 项）；时间预算 300~480s，本例预估 305s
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
    pkgsweep_package enumer \
        bin:/usr/bin/enumer
    pkgsweep_package erofs-utils \
        bin:/usr/bin/dump.erofs \
        bin:/usr/bin/fsck.erofs \
        bin:/usr/bin/mkfs.erofs \
        bin:/usr/bin/mount.erofs
    pkgsweep_package ethtool \
        bin:/usr/bin/ethtool
    pkgsweep_package exempi \
        bin:/usr/bin/exempi
    pkgsweep_package expect \
        bin:/usr/bin/autoexpect \
        bin:/usr/bin/dislocate \
        bin:/usr/bin/expect \
        bin:/usr/bin/ftp-rfc \
        bin:/usr/bin/kibitz \
        bin:/usr/bin/lpunlock \
        bin:/usr/bin/mkpasswd \
        bin:/usr/bin/multixterm \
        bin:/usr/bin/passmass \
        bin:/usr/bin/rftp \
        bin:/usr/bin/rlogin-cwd \
        bin:/usr/bin/timed-read \
        bin:/usr/bin/timed-run \
        bin:/usr/bin/tknewsbiff \
        bin:/usr/bin/tkpasswd \
        bin:/usr/bin/unbuffer \
        bin:/usr/bin/weather \
        bin:/usr/bin/xkibitz \
        bin:/usr/bin/xpstat
    pkgsweep_package eza \
        bin:/usr/bin/eza
    pkgsweep_package f2fs-tools \
        bin:/usr/bin/defrag.f2fs \
        bin:/usr/bin/dump.f2fs \
        bin:/usr/bin/f2fs_io \
        bin:/usr/bin/f2fscrypt \
        bin:/usr/bin/f2fslabel \
        bin:/usr/bin/fibmap.f2fs \
        bin:/usr/bin/fsck.f2fs \
        bin:/usr/bin/mkfs.f2fs \
        bin:/usr/bin/parse.f2fs \
        bin:/usr/bin/resize.f2fs \
        bin:/usr/bin/sload.f2fs
    pkgsweep_package fakeroot \
        bin:/usr/bin/faked \
        bin:/usr/bin/faked-sysv \
        bin:/usr/bin/faked-tcp \
        bin:/usr/bin/fakeroot \
        bin:/usr/bin/fakeroot-sysv \
        bin:/usr/bin/fakeroot-tcp
    pkgsweep_package falkon \
        bin:/usr/bin/falkon
    pkgsweep_package fastfetch \
        bin:/usr/bin/fastfetch
    pkgsweep_package fcitx5-chinese-addons \
        bin:/usr/bin/scel2org5
    pkgsweep_package fcitx5-configtool \
        bin:/usr/bin/fcitx5-config-qt \
        bin:/usr/bin/fcitx5-migrator \
        bin:/usr/bin/fcitx5-plasma-theme-generator \
        bin:/usr/bin/kbd-layout-viewer5
    pkgsweep_package fcitx5-gtk \
        bin:/usr/bin/fcitx5-gtk3-immodule-probing
    pkgsweep_package fd \
        bin:/usr/bin/fd
    pkgsweep_package fdupes \
        bin:/usr/bin/fdupes
    pkgsweep_package fio \
        bin:/usr/bin/fio \
        bin:/usr/bin/fio-btrace2fio \
        bin:/usr/bin/fio-dedupe \
        bin:/usr/bin/fio-genzipf \
        bin:/usr/bin/fio-histo-log-pctiles.py \
        bin:/usr/bin/fio-verify-state \
        bin:/usr/bin/fio2gnuplot \
        bin:/usr/bin/fio_generate_plots \
        bin:/usr/bin/fio_jsonplus_clat2csv \
        bin:/usr/bin/fiologparser.py \
        bin:/usr/bin/fiologparser_hist.py \
        bin:/usr/bin/genfio
    pkgsweep_package firebird \
        bin:/usr/bin/firebird-isql \
        bin:/usr/bin/gbak
    pkgsweep_package firecracker \
        bin:/usr/bin/firecracker
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
