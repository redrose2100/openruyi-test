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
# @Desc      :   包完整性扇扫 sweep-002 第 18 例：覆盖 18 个包（opencc openconnect openldap-client openmpi openntpd openresolv opensc opensp openzl os-prober osinfo-db-tools otf2bdf p7zip parallel partclone partimage partimage-server passt），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 116 项，unit 0 项）；时间预算 300~480s，本例预估 312s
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
    pkgsweep_package opencc \
        bin:/usr/bin/opencc \
        bin:/usr/bin/opencc_dict \
        bin:/usr/bin/opencc_phrase_extract
    pkgsweep_package openconnect \
        bin:/usr/bin/openconnect
    pkgsweep_package openldap-client \
        bin:/usr/bin/ldapadd \
        bin:/usr/bin/ldapcompare \
        bin:/usr/bin/ldapdelete \
        bin:/usr/bin/ldapexop \
        bin:/usr/bin/ldapmodify \
        bin:/usr/bin/ldapmodrdn \
        bin:/usr/bin/ldappasswd \
        bin:/usr/bin/ldapsearch \
        bin:/usr/bin/ldapurl \
        bin:/usr/bin/ldapvc \
        bin:/usr/bin/ldapwhoami
    pkgsweep_package openmpi \
        bin:/usr/bin/mpiexec \
        bin:/usr/bin/mpirun \
        bin:/usr/bin/ompi_info
    pkgsweep_package openntpd \
        bin:/usr/bin/ntpctl \
        bin:/usr/bin/ntpd
    pkgsweep_package openresolv \
        bin:/usr/bin/resolvconf \
        bin:/usr/bin/resolvconf.openresolv
    pkgsweep_package opensc \
        bin:/usr/bin/cardos-tool \
        bin:/usr/bin/cryptoflex-tool \
        bin:/usr/bin/dnie-tool \
        bin:/usr/bin/dtrust-tool \
        bin:/usr/bin/egk-tool \
        bin:/usr/bin/eidenv \
        bin:/usr/bin/gids-tool \
        bin:/usr/bin/goid-tool \
        bin:/usr/bin/iasecc-tool \
        bin:/usr/bin/netkey-tool \
        bin:/usr/bin/openpgp-tool \
        bin:/usr/bin/opensc-asn1 \
        bin:/usr/bin/opensc-explorer \
        bin:/usr/bin/opensc-tool \
        bin:/usr/bin/piv-tool \
        bin:/usr/bin/pkcs11-tool \
        bin:/usr/bin/pkcs15-crypt \
        bin:/usr/bin/pkcs15-init \
        bin:/usr/bin/pkcs15-tool \
        bin:/usr/bin/sc-hsm-tool \
        bin:/usr/bin/westcos-tool
    pkgsweep_package opensp \
        bin:/usr/bin/nsgmls \
        bin:/usr/bin/onsgmls \
        bin:/usr/bin/osgmlnorm \
        bin:/usr/bin/ospam \
        bin:/usr/bin/ospcat \
        bin:/usr/bin/ospent \
        bin:/usr/bin/osx \
        bin:/usr/bin/sgml2xml \
        bin:/usr/bin/sgmlnorm \
        bin:/usr/bin/spam \
        bin:/usr/bin/spent
    pkgsweep_package openzl \
        bin:/usr/bin/zli
    pkgsweep_package os-prober \
        bin:/usr/bin/linux-boot-prober \
        bin:/usr/bin/os-prober
    pkgsweep_package osinfo-db-tools \
        bin:/usr/bin/osinfo-db-export \
        bin:/usr/bin/osinfo-db-import \
        bin:/usr/bin/osinfo-db-path \
        bin:/usr/bin/osinfo-db-validate
    pkgsweep_package otf2bdf \
        bin:/usr/bin/otf2bdf
    pkgsweep_package p7zip \
        bin:/usr/bin/7za
    pkgsweep_package parallel \
        bin:/usr/bin/env_parallel \
        bin:/usr/bin/env_parallel.ash \
        bin:/usr/bin/env_parallel.bash \
        bin:/usr/bin/env_parallel.csh \
        bin:/usr/bin/env_parallel.dash \
        bin:/usr/bin/env_parallel.fish \
        bin:/usr/bin/env_parallel.ksh \
        bin:/usr/bin/env_parallel.mksh \
        bin:/usr/bin/env_parallel.pdksh \
        bin:/usr/bin/env_parallel.sh \
        bin:/usr/bin/env_parallel.tcsh \
        bin:/usr/bin/env_parallel.zsh \
        bin:/usr/bin/niceload \
        bin:/usr/bin/parallel \
        bin:/usr/bin/parcat \
        bin:/usr/bin/parset \
        bin:/usr/bin/parsort \
        bin:/usr/bin/sem \
        bin:/usr/bin/sql
    pkgsweep_package partclone \
        bin:/usr/bin/partclone.apfs \
        bin:/usr/bin/partclone.btrfs \
        bin:/usr/bin/partclone.chkimg \
        bin:/usr/bin/partclone.dd \
        bin:/usr/bin/partclone.exfat \
        bin:/usr/bin/partclone.ext2 \
        bin:/usr/bin/partclone.ext3 \
        bin:/usr/bin/partclone.ext4 \
        bin:/usr/bin/partclone.ext4dev \
        bin:/usr/bin/partclone.extfs \
        bin:/usr/bin/partclone.f2fs \
        bin:/usr/bin/partclone.fat \
        bin:/usr/bin/partclone.fat12 \
        bin:/usr/bin/partclone.fat16 \
        bin:/usr/bin/partclone.fat32 \
        bin:/usr/bin/partclone.hfs+ \
        bin:/usr/bin/partclone.hfsp \
        bin:/usr/bin/partclone.hfsplus \
        bin:/usr/bin/partclone.imager \
        bin:/usr/bin/partclone.info \
        bin:/usr/bin/partclone.minix \
        bin:/usr/bin/partclone.ntfs \
        bin:/usr/bin/partclone.ntfsfixboot \
        bin:/usr/bin/partclone.ntfsreloc \
        bin:/usr/bin/partclone.restore \
        bin:/usr/bin/partclone.vfat \
        bin:/usr/bin/partclone.xfs \
        bin:/usr/bin/partclone.zfs
    pkgsweep_package partimage \
        bin:/usr/bin/partimage
    pkgsweep_package partimage-server \
        bin:/usr/bin/partimaged
    pkgsweep_package passt \
        bin:/usr/bin/passt \
        bin:/usr/bin/passt-repair \
        bin:/usr/bin/pasta \
        bin:/usr/bin/pesto
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
