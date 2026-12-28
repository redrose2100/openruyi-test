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
# @Desc      :   包完整性扇扫 sweep-001 第 15 例：覆盖 18 个包（blktrace bluedevil boost-build box64 box64-configurator bpftool bpftrace breeze-style bubblewrap buddy-mlir buildx busybox byacc cairo-tools calamares capnproto capstone cargo-buckal），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 41 项，unit 0 项）；时间预算 300~480s，本例预估 313s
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
    pkgsweep_package blktrace \
        bin:/usr/bin/blkiomon \
        bin:/usr/bin/blkparse \
        bin:/usr/bin/blkrawverify \
        bin:/usr/bin/blktrace \
        bin:/usr/bin/bno_plot.py \
        bin:/usr/bin/btrace \
        bin:/usr/bin/btrecord \
        bin:/usr/bin/btreplay \
        bin:/usr/bin/btt \
        bin:/usr/bin/iowatcher \
        bin:/usr/bin/verify_blkparse
    pkgsweep_package bluedevil \
        bin:/usr/bin/bluedevil-sendfile \
        bin:/usr/bin/bluedevil-wizard
    pkgsweep_package boost-build \
        bin:/usr/bin/b2
    pkgsweep_package box64 \
        bin:/usr/bin/box64
    pkgsweep_package box64-configurator \
        bin:/usr/bin/box64-configurator
    pkgsweep_package bpftool \
        bin:/usr/bin/bpftool
    pkgsweep_package bpftrace \
        bin:/usr/bin/bpftrace \
        bin:/usr/bin/bpftrace-aotrt
    pkgsweep_package breeze-style \
        bin:/usr/bin/breeze-settings6
    pkgsweep_package bubblewrap \
        bin:/usr/bin/bwrap
    pkgsweep_package buddy-mlir \
        bin:/usr/bin/buddy-cli \
        bin:/usr/bin/buddy-frontendgen \
        bin:/usr/bin/buddy-llc \
        bin:/usr/bin/buddy-lsp-server \
        bin:/usr/bin/buddy-opt \
        bin:/usr/bin/buddy-server \
        bin:/usr/bin/buddy-translate \
        bin:/usr/bin/rax-inspect \
        bin:/usr/bin/rax-pack
    pkgsweep_package buildx \
        bin:/usr/bin/buildx
    pkgsweep_package busybox \
        bin:/usr/bin/busybox
    pkgsweep_package byacc \
        bin:/usr/bin/byacc
    pkgsweep_package cairo-tools \
        bin:/usr/bin/cairo-trace
    pkgsweep_package calamares \
        bin:/usr/bin/calamares
    pkgsweep_package capnproto \
        bin:/usr/bin/capnp \
        bin:/usr/bin/capnpc \
        bin:/usr/bin/capnpc-c++ \
        bin:/usr/bin/capnpc-capnp
    pkgsweep_package capstone \
        bin:/usr/bin/cstool
    pkgsweep_package cargo-buckal \
        bin:/usr/bin/cargo-buckal
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
