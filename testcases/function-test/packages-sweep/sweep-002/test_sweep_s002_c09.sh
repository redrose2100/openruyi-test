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
# @Desc      :   包完整性扇扫 sweep-002 第 9 例：覆盖 18 个包（konsole kscreen ksystemstats kustomize kwin kyua labwc labwc-tweaks lame lazygit ldns libabigail libabw libaccounts-glib libatasmart libavif libbluray libbpf-tools），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 139 项，unit 0 项）；时间预算 300~480s，本例预估 320s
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
    pkgsweep_package konsole \
        bin:/usr/bin/konsole \
        bin:/usr/bin/konsoleprofile
    pkgsweep_package kscreen \
        bin:/usr/bin/hdrcalibrator \
        bin:/usr/bin/kscreen-console \
        bin:/usr/bin/kscreenctl
    pkgsweep_package ksystemstats \
        bin:/usr/bin/kstatsviewer \
        bin:/usr/bin/ksystemstats
    pkgsweep_package kustomize \
        bin:/usr/bin/kustomize
    pkgsweep_package kwin \
        bin:/usr/bin/kwin_wayland \
        bin:/usr/bin/kwin_wayland_wrapper \
        bin:/usr/bin/kwindowprop
    pkgsweep_package kyua \
        bin:/usr/bin/kyua
    pkgsweep_package labwc \
        bin:/usr/bin/lab-sensible-terminal \
        bin:/usr/bin/labnag \
        bin:/usr/bin/labwc
    pkgsweep_package labwc-tweaks \
        bin:/usr/bin/labwc-tweaks
    pkgsweep_package lame \
        bin:/usr/bin/lame \
        bin:/usr/bin/mp3rtp
    pkgsweep_package lazygit \
        bin:/usr/bin/lazygit
    pkgsweep_package ldns \
        bin:/usr/bin/drill \
        bin:/usr/bin/ldns-chaos \
        bin:/usr/bin/ldns-compare-zones \
        bin:/usr/bin/ldns-config \
        bin:/usr/bin/ldns-dane \
        bin:/usr/bin/ldns-dpa \
        bin:/usr/bin/ldns-gen-zone \
        bin:/usr/bin/ldns-key2ds \
        bin:/usr/bin/ldns-keyfetcher \
        bin:/usr/bin/ldns-keygen \
        bin:/usr/bin/ldns-mx \
        bin:/usr/bin/ldns-notify \
        bin:/usr/bin/ldns-nsec3-hash \
        bin:/usr/bin/ldns-read-zone \
        bin:/usr/bin/ldns-resolver \
        bin:/usr/bin/ldns-revoke \
        bin:/usr/bin/ldns-rrsig \
        bin:/usr/bin/ldns-signzone \
        bin:/usr/bin/ldns-test-edns \
        bin:/usr/bin/ldns-testns \
        bin:/usr/bin/ldns-update \
        bin:/usr/bin/ldns-verify-zone \
        bin:/usr/bin/ldns-version \
        bin:/usr/bin/ldns-walk \
        bin:/usr/bin/ldns-zcat \
        bin:/usr/bin/ldns-zsplit \
        bin:/usr/bin/ldnsd
    pkgsweep_package libabigail \
        bin:/usr/bin/abicompat \
        bin:/usr/bin/abidiff \
        bin:/usr/bin/abidw \
        bin:/usr/bin/abilint \
        bin:/usr/bin/abipkgdiff \
        bin:/usr/bin/kmidiff
    pkgsweep_package libabw \
        bin:/usr/bin/abw2html \
        bin:/usr/bin/abw2raw \
        bin:/usr/bin/abw2text
    pkgsweep_package libaccounts-glib \
        bin:/usr/bin/ag-backup \
        bin:/usr/bin/ag-tool
    pkgsweep_package libatasmart \
        bin:/usr/bin/skdump \
        bin:/usr/bin/sktest
    pkgsweep_package libavif \
        bin:/usr/bin/avifdec \
        bin:/usr/bin/avifenc \
        bin:/usr/bin/avifgainmaputil
    pkgsweep_package libbluray \
        bin:/usr/bin/bd_info \
        bin:/usr/bin/bd_list_titles \
        bin:/usr/bin/bd_splice
    pkgsweep_package libbpf-tools \
        bin:/usr/bin/bpf-bashreadline \
        bin:/usr/bin/bpf-bcachefsdist \
        bin:/usr/bin/bpf-bcachefsslower \
        bin:/usr/bin/bpf-bindsnoop \
        bin:/usr/bin/bpf-biolatency \
        bin:/usr/bin/bpf-biopattern \
        bin:/usr/bin/bpf-biosnoop \
        bin:/usr/bin/bpf-biostacks \
        bin:/usr/bin/bpf-biotop \
        bin:/usr/bin/bpf-bitesize \
        bin:/usr/bin/bpf-btrfsdist \
        bin:/usr/bin/bpf-btrfsslower \
        bin:/usr/bin/bpf-cachestat \
        bin:/usr/bin/bpf-capable \
        bin:/usr/bin/bpf-cpudist \
        bin:/usr/bin/bpf-cpufreq \
        bin:/usr/bin/bpf-drsnoop \
        bin:/usr/bin/bpf-execsnoop \
        bin:/usr/bin/bpf-exitsnoop \
        bin:/usr/bin/bpf-ext4dist \
        bin:/usr/bin/bpf-ext4slower \
        bin:/usr/bin/bpf-f2fsdist \
        bin:/usr/bin/bpf-f2fsslower \
        bin:/usr/bin/bpf-filelife \
        bin:/usr/bin/bpf-filetop \
        bin:/usr/bin/bpf-fsdist \
        bin:/usr/bin/bpf-fsslower \
        bin:/usr/bin/bpf-funclatency \
        bin:/usr/bin/bpf-fusedist \
        bin:/usr/bin/bpf-fuseslower \
        bin:/usr/bin/bpf-futexctn \
        bin:/usr/bin/bpf-gethostlatency \
        bin:/usr/bin/bpf-hardirqs \
        bin:/usr/bin/bpf-javagc \
        bin:/usr/bin/bpf-killsnoop \
        bin:/usr/bin/bpf-klockstat \
        bin:/usr/bin/bpf-ksnoop \
        bin:/usr/bin/bpf-llcstat \
        bin:/usr/bin/bpf-mdflush \
        bin:/usr/bin/bpf-memleak \
        bin:/usr/bin/bpf-mountsnoop \
        bin:/usr/bin/bpf-nfsdist \
        bin:/usr/bin/bpf-nfsslower \
        bin:/usr/bin/bpf-numamove \
        bin:/usr/bin/bpf-offcputime \
        bin:/usr/bin/bpf-oomkill \
        bin:/usr/bin/bpf-opensnoop \
        bin:/usr/bin/bpf-profile \
        bin:/usr/bin/bpf-readahead \
        bin:/usr/bin/bpf-runqlat \
        bin:/usr/bin/bpf-runqlen \
        bin:/usr/bin/bpf-runqslower \
        bin:/usr/bin/bpf-sigsnoop \
        bin:/usr/bin/bpf-slabratetop \
        bin:/usr/bin/bpf-softirqs \
        bin:/usr/bin/bpf-solisten \
        bin:/usr/bin/bpf-statsnoop \
        bin:/usr/bin/bpf-syncsnoop \
        bin:/usr/bin/bpf-syscount \
        bin:/usr/bin/bpf-tcpconnect \
        bin:/usr/bin/bpf-tcpconnlat \
        bin:/usr/bin/bpf-tcplife \
        bin:/usr/bin/bpf-tcppktlat \
        bin:/usr/bin/bpf-tcprtt \
        bin:/usr/bin/bpf-tcpstates \
        bin:/usr/bin/bpf-tcpsynbl \
        bin:/usr/bin/bpf-tcptop \
        bin:/usr/bin/bpf-tcptracer \
        bin:/usr/bin/bpf-vfsstat \
        bin:/usr/bin/bpf-wakeuptime \
        bin:/usr/bin/bpf-xfsdist \
        bin:/usr/bin/bpf-xfsslower \
        bin:/usr/bin/bpf-zfsdist \
        bin:/usr/bin/bpf-zfsslower
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
