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
# @Desc      :   包完整性扇扫 sweep-003 第 16 例：覆盖 16 个包（zxing-cpp zziplib asciidoc bdf2psf bsdtar clonezilla cpp16 crontabs dblatex debuginfod-dummy-client dejagnu deltaiso dirmngr dms-cli drbl drpmsync），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 16（bin 212 项，unit 0 项）；时间预算 300~480s，本例预估 303s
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
    pkgsweep_package zxing-cpp \
        bin:/usr/bin/ZXingReader \
        bin:/usr/bin/ZXingWriter
    pkgsweep_package zziplib \
        bin:/usr/bin/unzip-mem \
        bin:/usr/bin/unzzip \
        bin:/usr/bin/unzzip-big \
        bin:/usr/bin/unzzip-mem \
        bin:/usr/bin/unzzip-mix \
        bin:/usr/bin/zzcat \
        bin:/usr/bin/zzdir \
        bin:/usr/bin/zzxorcat \
        bin:/usr/bin/zzxorcopy \
        bin:/usr/bin/zzxordir
    pkgsweep_package asciidoc \
        bin:/usr/bin/a2x \
        bin:/usr/bin/asciidoc
    pkgsweep_package bdf2psf \
        bin:/usr/bin/bdf2psf
    pkgsweep_package bsdtar \
        bin:/usr/bin/bsdcat \
        bin:/usr/bin/bsdcpio \
        bin:/usr/bin/bsdtar \
        bin:/usr/bin/bsdunzip
    pkgsweep_package clonezilla \
        bin:/usr/bin/clonezilla \
        bin:/usr/bin/cnvt-ocs-dev \
        bin:/usr/bin/cnvt-ocsiso-qcow2 \
        bin:/usr/bin/create-debian-live \
        bin:/usr/bin/create-drbl-live \
        bin:/usr/bin/create-drbl-live-by-pkg \
        bin:/usr/bin/create-gparted-live \
        bin:/usr/bin/create-ocs-tmp-img \
        bin:/usr/bin/create-ubuntu-live \
        bin:/usr/bin/cv-ocsimg-v1-to-v2 \
        bin:/usr/bin/drbl-ocs \
        bin:/usr/bin/drbl-ocs-live-prep \
        bin:/usr/bin/gen-torrent-from-ptcl \
        bin:/usr/bin/get-latest-ocs-live-ver \
        bin:/usr/bin/ocs-blk-dev-info \
        bin:/usr/bin/ocs-blkdev-sorter \
        bin:/usr/bin/ocs-btsrv \
        bin:/usr/bin/ocs-check-initrd-module \
        bin:/usr/bin/ocs-chkimg \
        bin:/usr/bin/ocs-chnthn \
        bin:/usr/bin/ocs-clean-disk-part-fs \
        bin:/usr/bin/ocs-cnvt-usb-zip-to-dsk \
        bin:/usr/bin/ocs-console-font-size \
        bin:/usr/bin/ocs-create-tmp-img \
        bin:/usr/bin/ocs-cvt-dev \
        bin:/usr/bin/ocs-cvtimg-comp \
        bin:/usr/bin/ocs-cvtimg-enc \
        bin:/usr/bin/ocs-decrypt-img \
        bin:/usr/bin/ocs-encrypt-img \
        bin:/usr/bin/ocs-expand-gpt-pt \
        bin:/usr/bin/ocs-expand-lvm \
        bin:/usr/bin/ocs-expand-mbr-pt \
        bin:/usr/bin/ocs-ezio-leecher \
        bin:/usr/bin/ocs-ezio-seeder \
        bin:/usr/bin/ocs-find-live-key \
        bin:/usr/bin/ocs-gen-bt-metainfo \
        bin:/usr/bin/ocs-gen-bt-slices \
        bin:/usr/bin/ocs-gen-grub2-efi-bldr \
        bin:/usr/bin/ocs-get-dev-info \
        bin:/usr/bin/ocs-get-nic-fw-lst \
        bin:/usr/bin/ocs-img-2-vdk \
        bin:/usr/bin/ocs-install-grub \
        bin:/usr/bin/ocs-iso \
        bin:/usr/bin/ocs-iso-2-onie \
        bin:/usr/bin/ocs-label-dev \
        bin:/usr/bin/ocs-lang-kbd-conf \
        bin:/usr/bin/ocs-langkbdconf-bterm \
        bin:/usr/bin/ocs-live \
        bin:/usr/bin/ocs-live-bind-mount \
        bin:/usr/bin/ocs-live-boot-menu \
        bin:/usr/bin/ocs-live-bug-report \
        bin:/usr/bin/ocs-live-dev \
        bin:/usr/bin/ocs-live-feed-img \
        bin:/usr/bin/ocs-live-final-action \
        bin:/usr/bin/ocs-live-gen-ubrd \
        bin:/usr/bin/ocs-live-general \
        bin:/usr/bin/ocs-live-get-img \
        bin:/usr/bin/ocs-live-netcfg \
        bin:/usr/bin/ocs-live-nicbonding \
        bin:/usr/bin/ocs-live-preload \
        bin:/usr/bin/ocs-live-repository \
        bin:/usr/bin/ocs-live-restore \
        bin:/usr/bin/ocs-live-run-menu \
        bin:/usr/bin/ocs-live-save \
        bin:/usr/bin/ocs-live-swap-kernel \
        bin:/usr/bin/ocs-live-time-sync \
        bin:/usr/bin/ocs-live-ver \
        bin:/usr/bin/ocs-lvm2-start \
        bin:/usr/bin/ocs-lvm2-stop \
        bin:/usr/bin/ocs-makeboot \
        bin:/usr/bin/ocs-match-checksum \
        bin:/usr/bin/ocs-mdraid-start \
        bin:/usr/bin/ocs-mdraid-stop \
        bin:/usr/bin/ocs-memtester \
        bin:/usr/bin/ocs-onthefly \
        bin:/usr/bin/ocs-park-disks \
        bin:/usr/bin/ocs-prep-repo \
        bin:/usr/bin/ocs-pt-512-4k-convert \
        bin:/usr/bin/ocs-pt-size-from-sf \
        bin:/usr/bin/ocs-purge-mdraid-layout \
        bin:/usr/bin/ocs-put-log-usb \
        bin:/usr/bin/ocs-put-signed-grub2-efi-bldr \
        bin:/usr/bin/ocs-related-srv \
        bin:/usr/bin/ocs-reset-kbd-lang \
        bin:/usr/bin/ocs-resize-part \
        bin:/usr/bin/ocs-restore-ebr \
        bin:/usr/bin/ocs-restore-mbr \
        bin:/usr/bin/ocs-restore-mdisks \
        bin:/usr/bin/ocs-restore-mdraid-layout \
        bin:/usr/bin/ocs-restore-veracrypt-vh \
        bin:/usr/bin/ocs-rm-win-swap-hib \
        bin:/usr/bin/ocs-run-boot-param \
        bin:/usr/bin/ocs-save-mdraid-layout \
        bin:/usr/bin/ocs-save-veracrypt-vh \
        bin:/usr/bin/ocs-scan-disk \
        bin:/usr/bin/ocs-socket \
        bin:/usr/bin/ocs-sr \
        bin:/usr/bin/ocs-srv-live \
        bin:/usr/bin/ocs-tune-conf-for-s3-swift \
        bin:/usr/bin/ocs-tune-conf-for-webdav \
        bin:/usr/bin/ocs-tux-postprocess \
        bin:/usr/bin/ocs-update-initrd \
        bin:/usr/bin/ocs-update-syslinux \
        bin:/usr/bin/ocsmgrd \
        bin:/usr/bin/prep-ocsroot \
        bin:/usr/bin/update-efi-nvram-boot-entry
    pkgsweep_package cpp16 \
        bin:/usr/bin/cpp-16
    pkgsweep_package crontabs \
        bin:/usr/bin/run-parts
    pkgsweep_package dblatex \
        bin:/usr/bin/dblatex
    pkgsweep_package debuginfod-dummy-client \
        bin:/usr/bin/debuginfod-find
    pkgsweep_package dejagnu \
        bin:/usr/bin/dejagnu \
        bin:/usr/bin/runtest
    pkgsweep_package deltaiso \
        bin:/usr/bin/applydeltaiso \
        bin:/usr/bin/fragiso \
        bin:/usr/bin/makedeltaiso
    pkgsweep_package dirmngr \
        bin:/usr/bin/dirmngr \
        bin:/usr/bin/dirmngr-client
    pkgsweep_package dms-cli \
        bin:/usr/bin/dms
    pkgsweep_package drbl \
        bin:/usr/bin/Forcevideo-drbl-live \
        bin:/usr/bin/dcs \
        bin:/usr/bin/drbl-3n-conf \
        bin:/usr/bin/drbl-add-vir-netdev \
        bin:/usr/bin/drbl-all-service \
        bin:/usr/bin/drbl-aoe-img-dump \
        bin:/usr/bin/drbl-aoe-serv \
        bin:/usr/bin/drbl-autologin-env-reset \
        bin:/usr/bin/drbl-autologin-home-reset \
        bin:/usr/bin/drbl-bug-report \
        bin:/usr/bin/drbl-clean-autologin-account \
        bin:/usr/bin/drbl-clean-dhcpd-leases \
        bin:/usr/bin/drbl-client-reautologin \
        bin:/usr/bin/drbl-client-root-passwd \
        bin:/usr/bin/drbl-client-service \
        bin:/usr/bin/drbl-client-switch \
        bin:/usr/bin/drbl-client-system-select \
        bin:/usr/bin/drbl-collect-mac \
        bin:/usr/bin/drbl-cp \
        bin:/usr/bin/drbl-cp-host \
        bin:/usr/bin/drbl-cp-user \
        bin:/usr/bin/drbl-doit \
        bin:/usr/bin/drbl-find-dhcp-srv \
        bin:/usr/bin/drbl-fuh \
        bin:/usr/bin/drbl-fuh-get \
        bin:/usr/bin/drbl-fuh-put \
        bin:/usr/bin/drbl-fuh-rm \
        bin:/usr/bin/drbl-fuu \
        bin:/usr/bin/drbl-fuu-get \
        bin:/usr/bin/drbl-fuu-put \
        bin:/usr/bin/drbl-fuu-rm \
        bin:/usr/bin/drbl-gen-grub-efi-nb \
        bin:/usr/bin/drbl-get-host \
        bin:/usr/bin/drbl-get-user \
        bin:/usr/bin/drbl-host-cp \
        bin:/usr/bin/drbl-host-get \
        bin:/usr/bin/drbl-host-rm \
        bin:/usr/bin/drbl-live \
        bin:/usr/bin/drbl-live-boinc \
        bin:/usr/bin/drbl-live-hadoop \
        bin:/usr/bin/drbl-login-switch \
        bin:/usr/bin/drbl-netinstall \
        bin:/usr/bin/drbl-proxy-dhcp \
        bin:/usr/bin/drbl-pxelinux-passwd \
        bin:/usr/bin/drbl-rm-host \
        bin:/usr/bin/drbl-rm-user \
        bin:/usr/bin/drbl-run-parts \
        bin:/usr/bin/drbl-sl \
        bin:/usr/bin/drbl-swapfile \
        bin:/usr/bin/drbl-syslinux-efi-pxe-sw \
        bin:/usr/bin/drbl-syslinux-netinstall \
        bin:/usr/bin/drbl-uriparse \
        bin:/usr/bin/drbl-usb-netinstall \
        bin:/usr/bin/drbl-user-cp \
        bin:/usr/bin/drbl-user-env-reset \
        bin:/usr/bin/drbl-user-get \
        bin:/usr/bin/drbl-user-rm \
        bin:/usr/bin/drbl-useradd \
        bin:/usr/bin/drbl-useradd-file \
        bin:/usr/bin/drbl-useradd-list \
        bin:/usr/bin/drbl-useradd-range \
        bin:/usr/bin/drbl-userdel \
        bin:/usr/bin/drbl-userdel-file \
        bin:/usr/bin/drbl-userdel-list \
        bin:/usr/bin/drbl-userdel-range \
        bin:/usr/bin/drbl-wakeonlan \
        bin:/usr/bin/drbl4imp \
        bin:/usr/bin/drblpush \
        bin:/usr/bin/drblsrv \
        bin:/usr/bin/drblsrv-offline \
        bin:/usr/bin/gen-grub-efi-nb-menu \
        bin:/usr/bin/generate-pxe-menu \
        bin:/usr/bin/get-drbl-conf-param \
        bin:/usr/bin/mknic-nbi
    pkgsweep_package drpmsync \
        bin:/usr/bin/drpmsync
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
