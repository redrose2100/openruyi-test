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
# @Desc      :   包完整性扇扫 sweep-003 第 7 例：覆盖 18 个包（rhash ripgrep rocfft-test rocksdb rocm-bandwidth-test rocm-core rocm-smi rocminfo rpmautospec rpmdevtools rpminspect rubberband ruyi samurai sane-backends sassc sbsigntools sccache），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 72 项，unit 0 项）；时间预算 300~480s，本例预估 305s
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
    pkgsweep_package rhash \
        bin:/usr/bin/ed2k-link \
        bin:/usr/bin/edonr256-hash \
        bin:/usr/bin/edonr512-hash \
        bin:/usr/bin/gost12-256-hash \
        bin:/usr/bin/gost12-512-hash \
        bin:/usr/bin/has160-hash \
        bin:/usr/bin/magnet-link \
        bin:/usr/bin/rhash \
        bin:/usr/bin/sfv-hash \
        bin:/usr/bin/tiger-hash \
        bin:/usr/bin/tth-hash \
        bin:/usr/bin/whirlpool-hash
    pkgsweep_package ripgrep \
        bin:/usr/bin/rg
    pkgsweep_package rocfft-test \
        bin:/usr/bin/rocfft-test \
        bin:/usr/bin/rtc_helper_crash
    pkgsweep_package rocksdb \
        bin:/usr/bin/cache_bench \
        bin:/usr/bin/db_bench \
        bin:/usr/bin/ldb \
        bin:/usr/bin/sst_dump
    pkgsweep_package rocm-bandwidth-test \
        bin:/usr/bin/rocm-bandwidth-test
    pkgsweep_package rocm-core \
        bin:/usr/bin/rdhc
    pkgsweep_package rocm-smi \
        bin:/usr/bin/rocm-smi
    pkgsweep_package rocminfo \
        bin:/usr/bin/rocm_agent_enumerator \
        bin:/usr/bin/rocminfo
    pkgsweep_package rpmautospec \
        bin:/usr/bin/rpmautospec
    pkgsweep_package rpmdevtools \
        bin:/usr/bin/rpmargs \
        bin:/usr/bin/rpmdev-bumpspec \
        bin:/usr/bin/rpmdev-checksig \
        bin:/usr/bin/rpmdev-cksum \
        bin:/usr/bin/rpmdev-diff \
        bin:/usr/bin/rpmdev-extract \
        bin:/usr/bin/rpmdev-md5 \
        bin:/usr/bin/rpmdev-newinit \
        bin:/usr/bin/rpmdev-newspec \
        bin:/usr/bin/rpmdev-packager \
        bin:/usr/bin/rpmdev-rmdevelrpms \
        bin:/usr/bin/rpmdev-setuptree \
        bin:/usr/bin/rpmdev-sha1 \
        bin:/usr/bin/rpmdev-sha224 \
        bin:/usr/bin/rpmdev-sha256 \
        bin:/usr/bin/rpmdev-sha384 \
        bin:/usr/bin/rpmdev-sha512 \
        bin:/usr/bin/rpmdev-sort \
        bin:/usr/bin/rpmdev-spectool \
        bin:/usr/bin/rpmdev-sum \
        bin:/usr/bin/rpmdev-vercmp \
        bin:/usr/bin/rpmdev-wipetree \
        bin:/usr/bin/rpmelfsym \
        bin:/usr/bin/rpmfile \
        bin:/usr/bin/rpminfo \
        bin:/usr/bin/rpmls \
        bin:/usr/bin/rpmpeek \
        bin:/usr/bin/rpmsodiff \
        bin:/usr/bin/rpmsoname
    pkgsweep_package rpminspect \
        bin:/usr/bin/rpminspect
    pkgsweep_package rubberband \
        bin:/usr/bin/rubberband \
        bin:/usr/bin/rubberband-r3
    pkgsweep_package ruyi \
        bin:/usr/bin/ruyi
    pkgsweep_package samurai \
        bin:/usr/bin/samu
    pkgsweep_package sane-backends \
        bin:/usr/bin/gamma4scanimage \
        bin:/usr/bin/sane-find-scanner \
        bin:/usr/bin/saned \
        bin:/usr/bin/scanimage \
        bin:/usr/bin/umax_pp
    pkgsweep_package sassc \
        bin:/usr/bin/sassc
    pkgsweep_package sbsigntools \
        bin:/usr/bin/sbattach \
        bin:/usr/bin/sbkeysync \
        bin:/usr/bin/sbsiglist \
        bin:/usr/bin/sbsign \
        bin:/usr/bin/sbvarsign \
        bin:/usr/bin/sbverify
    pkgsweep_package sccache \
        bin:/usr/bin/sccache
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
