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
# @Desc      :   包完整性扇扫 sweep-001 第 20 例：覆盖 18 个包（dperf draco dracut-kiwi-verity dracut-tools dropwatch dust dwarfs dwarves dwz easybox ebook-tools eccodes ed editorconfig-core-c efibootmgr efitools emacs enchant），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 90 项，unit 0 项）；时间预算 300~480s，本例预估 315s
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
    pkgsweep_package dperf \
        bin:/usr/bin/dperf
    pkgsweep_package draco \
        bin:/usr/bin/draco_decoder \
        bin:/usr/bin/draco_decoder-1.5.9 \
        bin:/usr/bin/draco_encoder \
        bin:/usr/bin/draco_encoder-1.5.9
    pkgsweep_package dracut-kiwi-verity \
        bin:/usr/bin/kiwi-parse-verity
    pkgsweep_package dracut-tools \
        bin:/usr/bin/dracut-catimages
    pkgsweep_package dropwatch \
        bin:/usr/bin/dropwatch \
        bin:/usr/bin/dwdump
    pkgsweep_package dust \
        bin:/usr/bin/dust
    pkgsweep_package dwarfs \
        bin:/usr/bin/dwarfs \
        bin:/usr/bin/dwarfsck \
        bin:/usr/bin/dwarfsextract \
        bin:/usr/bin/mkdwarfs \
        bin:/usr/bin/mount.dwarfs
    pkgsweep_package dwarves \
        bin:/usr/bin/btfdiff \
        bin:/usr/bin/codiff \
        bin:/usr/bin/ctracer \
        bin:/usr/bin/dtagnames \
        bin:/usr/bin/fullcircle \
        bin:/usr/bin/pahole \
        bin:/usr/bin/pdwtags \
        bin:/usr/bin/pfunct \
        bin:/usr/bin/pglobal \
        bin:/usr/bin/prefcnt \
        bin:/usr/bin/scncopy \
        bin:/usr/bin/syscse
    pkgsweep_package dwz \
        bin:/usr/bin/dwz
    pkgsweep_package easybox \
        bin:/usr/bin/easybox
    pkgsweep_package ebook-tools \
        bin:/usr/bin/einfo \
        bin:/usr/bin/lit2epub
    pkgsweep_package eccodes \
        bin:/usr/bin/bufr_compare \
        bin:/usr/bin/bufr_compare_dir \
        bin:/usr/bin/bufr_copy \
        bin:/usr/bin/bufr_count \
        bin:/usr/bin/bufr_dump \
        bin:/usr/bin/bufr_filter \
        bin:/usr/bin/bufr_get \
        bin:/usr/bin/bufr_index_build \
        bin:/usr/bin/bufr_ls \
        bin:/usr/bin/bufr_set \
        bin:/usr/bin/codes_bufr_filter \
        bin:/usr/bin/codes_config \
        bin:/usr/bin/codes_count \
        bin:/usr/bin/codes_export_resource \
        bin:/usr/bin/codes_info \
        bin:/usr/bin/codes_parser \
        bin:/usr/bin/codes_split_file \
        bin:/usr/bin/grib2ppm \
        bin:/usr/bin/grib_compare \
        bin:/usr/bin/grib_copy \
        bin:/usr/bin/grib_count \
        bin:/usr/bin/grib_dump \
        bin:/usr/bin/grib_filter \
        bin:/usr/bin/grib_get \
        bin:/usr/bin/grib_get_data \
        bin:/usr/bin/grib_histogram \
        bin:/usr/bin/grib_index_build \
        bin:/usr/bin/grib_ls \
        bin:/usr/bin/grib_set \
        bin:/usr/bin/gts_compare \
        bin:/usr/bin/gts_copy \
        bin:/usr/bin/gts_count \
        bin:/usr/bin/gts_dump \
        bin:/usr/bin/gts_filter \
        bin:/usr/bin/gts_get \
        bin:/usr/bin/gts_ls
    pkgsweep_package ed \
        bin:/usr/bin/ed \
        bin:/usr/bin/red
    pkgsweep_package editorconfig-core-c \
        bin:/usr/bin/editorconfig \
        bin:/usr/bin/editorconfig-0.12.11
    pkgsweep_package efibootmgr \
        bin:/usr/bin/efibootdump \
        bin:/usr/bin/efibootmgr
    pkgsweep_package efitools \
        bin:/usr/bin/cert-to-efi-hash-list \
        bin:/usr/bin/cert-to-efi-sig-list \
        bin:/usr/bin/efi-readvar \
        bin:/usr/bin/efi-updatevar \
        bin:/usr/bin/efitool-mkusb \
        bin:/usr/bin/flash-var \
        bin:/usr/bin/hash-to-efi-sig-list \
        bin:/usr/bin/sig-list-to-certs \
        bin:/usr/bin/sign-efi-sig-list
    pkgsweep_package emacs \
        bin:/usr/bin/ebrowse \
        bin:/usr/bin/emacs \
        bin:/usr/bin/emacs-30.2 \
        bin:/usr/bin/emacsclient \
        bin:/usr/bin/etags.emacs \
        bin:/usr/bin/gctags
    pkgsweep_package enchant \
        bin:/usr/bin/enchant-2 \
        bin:/usr/bin/enchant-lsmod-2
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
