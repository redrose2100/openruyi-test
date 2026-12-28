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
# @Desc      :   包完整性扇扫 sweep-002 第 17 例：覆盖 18 个包（mtd-utils mtd-utils-ubi mtools mtr mujs muon musl-clang musl-gcc mythes nasm nats-server netperf nexttrace niri noctalia nss_wrapper obs-build open-vmdk），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 110 项，unit 0 项）；时间预算 300~480s，本例预估 315s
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
    pkgsweep_package mtd-utils \
        bin:/usr/bin/doc_loadbios \
        bin:/usr/bin/docfdisk \
        bin:/usr/bin/fectest \
        bin:/usr/bin/flash_erase \
        bin:/usr/bin/flash_eraseall \
        bin:/usr/bin/flash_lock \
        bin:/usr/bin/flash_otp_dump \
        bin:/usr/bin/flash_otp_erase \
        bin:/usr/bin/flash_otp_info \
        bin:/usr/bin/flash_otp_lock \
        bin:/usr/bin/flash_otp_write \
        bin:/usr/bin/flash_unlock \
        bin:/usr/bin/flashcp \
        bin:/usr/bin/ftl_check \
        bin:/usr/bin/ftl_format \
        bin:/usr/bin/jffs2dump \
        bin:/usr/bin/jffs2reader \
        bin:/usr/bin/lsmtd \
        bin:/usr/bin/mkfs.jffs2 \
        bin:/usr/bin/mkfs.ubifs \
        bin:/usr/bin/mtd_debug \
        bin:/usr/bin/mtdinfo \
        bin:/usr/bin/mtdpart \
        bin:/usr/bin/nanddump \
        bin:/usr/bin/nandflipbits \
        bin:/usr/bin/nandtest \
        bin:/usr/bin/nandwrite \
        bin:/usr/bin/nftl_format \
        bin:/usr/bin/nftldump \
        bin:/usr/bin/recv_image \
        bin:/usr/bin/rfddump \
        bin:/usr/bin/rfdformat \
        bin:/usr/bin/serve_image \
        bin:/usr/bin/sumtool
    pkgsweep_package mtd-utils-ubi \
        bin:/usr/bin/fsck.ubifs \
        bin:/usr/bin/mount.ubifs \
        bin:/usr/bin/ubiattach \
        bin:/usr/bin/ubiblock \
        bin:/usr/bin/ubicrc32 \
        bin:/usr/bin/ubidetach \
        bin:/usr/bin/ubiformat \
        bin:/usr/bin/ubihealthd \
        bin:/usr/bin/ubimkvol \
        bin:/usr/bin/ubinfo \
        bin:/usr/bin/ubinize \
        bin:/usr/bin/ubirename \
        bin:/usr/bin/ubirmvol \
        bin:/usr/bin/ubirsvol \
        bin:/usr/bin/ubiscan \
        bin:/usr/bin/ubiupdatevol
    pkgsweep_package mtools \
        bin:/usr/bin/amuFormat.sh \
        bin:/usr/bin/lz \
        bin:/usr/bin/mattrib \
        bin:/usr/bin/mbadblocks \
        bin:/usr/bin/mcat \
        bin:/usr/bin/mcd \
        bin:/usr/bin/mcheck \
        bin:/usr/bin/mcomp \
        bin:/usr/bin/mcopy \
        bin:/usr/bin/mdel \
        bin:/usr/bin/mdeltree \
        bin:/usr/bin/mdir \
        bin:/usr/bin/mdoctorfat \
        bin:/usr/bin/mdu \
        bin:/usr/bin/mformat \
        bin:/usr/bin/minfo \
        bin:/usr/bin/mkmanifest \
        bin:/usr/bin/mlabel \
        bin:/usr/bin/mmd \
        bin:/usr/bin/mmount \
        bin:/usr/bin/mmove \
        bin:/usr/bin/mpartition \
        bin:/usr/bin/mrd \
        bin:/usr/bin/mren \
        bin:/usr/bin/mshortname \
        bin:/usr/bin/mshowfat \
        bin:/usr/bin/mtools \
        bin:/usr/bin/mtoolstest \
        bin:/usr/bin/mtype \
        bin:/usr/bin/mxtar \
        bin:/usr/bin/mzip \
        bin:/usr/bin/tgz \
        bin:/usr/bin/uz
    pkgsweep_package mtr \
        bin:/usr/bin/mtr \
        bin:/usr/bin/mtr-packet
    pkgsweep_package mujs \
        bin:/usr/bin/mujs \
        bin:/usr/bin/mujs-pp
    pkgsweep_package muon \
        bin:/usr/bin/muon
    pkgsweep_package musl-clang \
        bin:/usr/bin/ld.musl-clang \
        bin:/usr/bin/musl-clang
    pkgsweep_package musl-gcc \
        bin:/usr/bin/musl-gcc
    pkgsweep_package mythes \
        bin:/usr/bin/th_gen_idx.pl
    pkgsweep_package nasm \
        bin:/usr/bin/nasm \
        bin:/usr/bin/ndisasm
    pkgsweep_package nats-server \
        bin:/usr/bin/nats-server
    pkgsweep_package netperf \
        bin:/usr/bin/netperf \
        bin:/usr/bin/netserver
    pkgsweep_package nexttrace \
        bin:/usr/bin/nexttrace
    pkgsweep_package niri \
        bin:/usr/bin/niri \
        bin:/usr/bin/niri-session
    pkgsweep_package noctalia \
        bin:/usr/bin/noctalia
    pkgsweep_package nss_wrapper \
        bin:/usr/bin/nss_wrapper.pl
    pkgsweep_package obs-build \
        bin:/usr/bin/build \
        bin:/usr/bin/buildvc \
        bin:/usr/bin/pbuild \
        bin:/usr/bin/unrpm
    pkgsweep_package open-vmdk \
        bin:/usr/bin/mkova.sh \
        bin:/usr/bin/ova-compose \
        bin:/usr/bin/ovfenv \
        bin:/usr/bin/vmdk-convert
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
