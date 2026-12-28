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
# @Desc      :   包完整性扇扫 sweep-003 第 17 例：覆盖 18 个包（ecbuild envsubst firewall-applet firewall-config flang gitk hipcc infiniband-diags integritysetup itstool kwalletd6 kwrite lemon libibverbs-utils librdmacm-utils lld lldb lynis），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 82 项，unit 0 项）；时间预算 300~480s，本例预估 305s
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
    pkgsweep_package ecbuild \
        bin:/usr/bin/ecbuild
    pkgsweep_package envsubst \
        bin:/usr/bin/envsubst
    pkgsweep_package firewall-applet \
        bin:/usr/bin/firewall-applet
    pkgsweep_package firewall-config \
        bin:/usr/bin/firewall-config
    pkgsweep_package flang \
        bin:/usr/bin/bbc \
        bin:/usr/bin/fir-opt \
        bin:/usr/bin/flang \
        bin:/usr/bin/flang-new \
        bin:/usr/bin/tco
    pkgsweep_package gitk \
        bin:/usr/bin/gitk
    pkgsweep_package hipcc \
        bin:/usr/bin/hipcc \
        bin:/usr/bin/hipconfig \
        bin:/usr/bin/hipvars.pm
    pkgsweep_package infiniband-diags \
        bin:/usr/bin/check_lft_balance.pl \
        bin:/usr/bin/dump_fts \
        bin:/usr/bin/dump_lfts.sh \
        bin:/usr/bin/dump_mfts.sh \
        bin:/usr/bin/ibaddr \
        bin:/usr/bin/ibcacheedit \
        bin:/usr/bin/ibccconfig \
        bin:/usr/bin/ibccquery \
        bin:/usr/bin/ibfindnodesusing.pl \
        bin:/usr/bin/ibhosts \
        bin:/usr/bin/ibidsverify.pl \
        bin:/usr/bin/iblinkinfo \
        bin:/usr/bin/ibnetdiscover \
        bin:/usr/bin/ibnodes \
        bin:/usr/bin/ibping \
        bin:/usr/bin/ibportstate \
        bin:/usr/bin/ibqueryerrors \
        bin:/usr/bin/ibroute \
        bin:/usr/bin/ibrouters \
        bin:/usr/bin/ibstat \
        bin:/usr/bin/ibstatus \
        bin:/usr/bin/ibswitches \
        bin:/usr/bin/ibsysstat \
        bin:/usr/bin/ibtracert \
        bin:/usr/bin/perfquery \
        bin:/usr/bin/saquery \
        bin:/usr/bin/sminfo \
        bin:/usr/bin/smpdump \
        bin:/usr/bin/smpquery \
        bin:/usr/bin/vendstat
    pkgsweep_package integritysetup \
        bin:/usr/bin/integritysetup
    pkgsweep_package itstool \
        bin:/usr/bin/itstool
    pkgsweep_package kwalletd6 \
        bin:/usr/bin/ksecretd \
        bin:/usr/bin/kwalletd6
    pkgsweep_package kwrite \
        bin:/usr/bin/kwrite
    pkgsweep_package lemon \
        bin:/usr/bin/lemon
    pkgsweep_package libibverbs-utils \
        bin:/usr/bin/ibv_asyncwatch \
        bin:/usr/bin/ibv_devices \
        bin:/usr/bin/ibv_devinfo \
        bin:/usr/bin/ibv_rc_pingpong \
        bin:/usr/bin/ibv_srq_pingpong \
        bin:/usr/bin/ibv_uc_pingpong \
        bin:/usr/bin/ibv_ud_pingpong \
        bin:/usr/bin/ibv_xsrq_pingpong
    pkgsweep_package librdmacm-utils \
        bin:/usr/bin/cmtime \
        bin:/usr/bin/mckey \
        bin:/usr/bin/rcopy \
        bin:/usr/bin/rdma_client \
        bin:/usr/bin/rdma_server \
        bin:/usr/bin/rdma_xclient \
        bin:/usr/bin/rdma_xserver \
        bin:/usr/bin/riostream \
        bin:/usr/bin/rping \
        bin:/usr/bin/rstream \
        bin:/usr/bin/ucmatose \
        bin:/usr/bin/udaddy \
        bin:/usr/bin/udpong
    pkgsweep_package lld \
        bin:/usr/bin/ld.lld \
        bin:/usr/bin/ld64.lld \
        bin:/usr/bin/lld \
        bin:/usr/bin/lld-link \
        bin:/usr/bin/wasm-ld
    pkgsweep_package lldb \
        bin:/usr/bin/lldb \
        bin:/usr/bin/lldb-argdumper \
        bin:/usr/bin/lldb-dap \
        bin:/usr/bin/lldb-instr \
        bin:/usr/bin/lldb-mcp \
        bin:/usr/bin/lldb-server
    pkgsweep_package lynis \
        bin:/usr/bin/lynis
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
