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
# @Desc      :   包完整性扇扫 sweep-003 第 9 例：覆盖 18 个包（slurp socat softhsm sonobuoy source-highlight sparse spdk spdk-tools speex spirv-cross spirv-llvm-translator sq-cryptoki sql-migrate sqlcipher squashfuse srt sscg sshpass），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 57 项，unit 0 项）；时间预算 300~480s，本例预估 303s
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
    pkgsweep_package slurp \
        bin:/usr/bin/slurp
    pkgsweep_package socat \
        bin:/usr/bin/filan \
        bin:/usr/bin/procan \
        bin:/usr/bin/socat \
        bin:/usr/bin/socat-broker.sh \
        bin:/usr/bin/socat-chain.sh \
        bin:/usr/bin/socat-mux.sh \
        bin:/usr/bin/socat1
    pkgsweep_package softhsm \
        bin:/usr/bin/softhsm2-dump-file \
        bin:/usr/bin/softhsm2-keyconv \
        bin:/usr/bin/softhsm2-migrate \
        bin:/usr/bin/softhsm2-util
    pkgsweep_package sonobuoy \
        bin:/usr/bin/sonobuoy
    pkgsweep_package source-highlight \
        bin:/usr/bin/check-regexp \
        bin:/usr/bin/cpp2html \
        bin:/usr/bin/java2html \
        bin:/usr/bin/source-highlight \
        bin:/usr/bin/source-highlight-esc.sh \
        bin:/usr/bin/source-highlight-settings \
        bin:/usr/bin/src-hilite-lesspipe.sh
    pkgsweep_package sparse \
        bin:/usr/bin/c2xml \
        bin:/usr/bin/cgcc \
        bin:/usr/bin/semind \
        bin:/usr/bin/sparse
    pkgsweep_package spdk \
        bin:/usr/bin/iscsi_tgt \
        bin:/usr/bin/nvmf_tgt \
        bin:/usr/bin/spdk-setup \
        bin:/usr/bin/spdk_bdevperf \
        bin:/usr/bin/spdk_dd \
        bin:/usr/bin/spdk_lspci \
        bin:/usr/bin/spdk_nvme_discover \
        bin:/usr/bin/spdk_nvme_identify \
        bin:/usr/bin/spdk_nvme_perf \
        bin:/usr/bin/spdk_tgt \
        bin:/usr/bin/spdk_top \
        bin:/usr/bin/spdk_trace \
        bin:/usr/bin/spdk_trace_record \
        bin:/usr/bin/vhost
    pkgsweep_package spdk-tools \
        bin:/usr/bin/spdk-cli \
        bin:/usr/bin/spdk-mcp \
        bin:/usr/bin/spdk-rpc \
        bin:/usr/bin/spdk-sma
    pkgsweep_package speex \
        bin:/usr/bin/speexdec \
        bin:/usr/bin/speexenc
    pkgsweep_package spirv-cross \
        bin:/usr/bin/spirv-cross
    pkgsweep_package spirv-llvm-translator \
        bin:/usr/bin/llvm-spirv
    pkgsweep_package sq-cryptoki \
        bin:/usr/bin/sq-cryptoki
    pkgsweep_package sql-migrate \
        bin:/usr/bin/sql-migrate
    pkgsweep_package sqlcipher \
        bin:/usr/bin/sqlcipher
    pkgsweep_package squashfuse \
        bin:/usr/bin/squashfuse \
        bin:/usr/bin/squashfuse_ll
    pkgsweep_package srt \
        bin:/usr/bin/srt-ffplay \
        bin:/usr/bin/srt-file-transmit \
        bin:/usr/bin/srt-live-transmit \
        bin:/usr/bin/srt-tunnel
    pkgsweep_package sscg \
        bin:/usr/bin/sscg
    pkgsweep_package sshpass \
        bin:/usr/bin/sshpass
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
