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
# @Desc      :   包完整性扇扫 sweep-001 第 19 例：覆盖 17 个包（curl-impersonate-chrome dash db-utils dbus-broker dbus-glib dbus-tools dconf ddcutil debugedit diffstat direnv djvulibre dmidecode docbook2x dos2unix doxygen dpdk-tools），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 17（bin 113 项，unit 0 项）；时间预算 300~480s，本例预估 319s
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
    pkgsweep_package curl-impersonate-chrome \
        bin:/usr/bin/curl-impersonate-chrome \
        bin:/usr/bin/curl-impersonate-chrome-config \
        bin:/usr/bin/curl_chrome100 \
        bin:/usr/bin/curl_chrome101 \
        bin:/usr/bin/curl_chrome104 \
        bin:/usr/bin/curl_chrome107 \
        bin:/usr/bin/curl_chrome110 \
        bin:/usr/bin/curl_chrome116 \
        bin:/usr/bin/curl_chrome119 \
        bin:/usr/bin/curl_chrome120 \
        bin:/usr/bin/curl_chrome123 \
        bin:/usr/bin/curl_chrome124 \
        bin:/usr/bin/curl_chrome99 \
        bin:/usr/bin/curl_chrome99_android \
        bin:/usr/bin/curl_edge101 \
        bin:/usr/bin/curl_edge99 \
        bin:/usr/bin/curl_firefox120 \
        bin:/usr/bin/curl_safari15_3 \
        bin:/usr/bin/curl_safari15_5 \
        bin:/usr/bin/curl_safari17_0 \
        bin:/usr/bin/curl_safari17_2_ios
    pkgsweep_package dash \
        bin:/usr/bin/dash
    pkgsweep_package db-utils \
        bin:/usr/bin/db_archive \
        bin:/usr/bin/db_checkpoint \
        bin:/usr/bin/db_convert \
        bin:/usr/bin/db_deadlock \
        bin:/usr/bin/db_dump \
        bin:/usr/bin/db_hotbackup \
        bin:/usr/bin/db_load \
        bin:/usr/bin/db_log_verify \
        bin:/usr/bin/db_printlog \
        bin:/usr/bin/db_recover \
        bin:/usr/bin/db_replicate \
        bin:/usr/bin/db_stat \
        bin:/usr/bin/db_tuner \
        bin:/usr/bin/db_upgrade \
        bin:/usr/bin/db_verify
    pkgsweep_package dbus-broker \
        bin:/usr/bin/dbus-broker
    pkgsweep_package dbus-glib \
        bin:/usr/bin/dbus-binding-tool
    pkgsweep_package dbus-tools \
        bin:/usr/bin/dbus-cleanup-sockets \
        bin:/usr/bin/dbus-daemon \
        bin:/usr/bin/dbus-monitor \
        bin:/usr/bin/dbus-run-session \
        bin:/usr/bin/dbus-send \
        bin:/usr/bin/dbus-test-tool \
        bin:/usr/bin/dbus-update-activation-environment \
        bin:/usr/bin/dbus-uuidgen
    pkgsweep_package dconf \
        bin:/usr/bin/dconf
    pkgsweep_package ddcutil \
        bin:/usr/bin/ddcutil
    pkgsweep_package debugedit \
        bin:/usr/bin/debugedit \
        bin:/usr/bin/debugedit-classify-ar
    pkgsweep_package diffstat \
        bin:/usr/bin/diffstat
    pkgsweep_package direnv \
        bin:/usr/bin/direnv
    pkgsweep_package djvulibre \
        bin:/usr/bin/any2djvu \
        bin:/usr/bin/bzz \
        bin:/usr/bin/c44 \
        bin:/usr/bin/cjb2 \
        bin:/usr/bin/cpaldjvu \
        bin:/usr/bin/csepdjvu \
        bin:/usr/bin/ddjvu \
        bin:/usr/bin/djvm \
        bin:/usr/bin/djvmcvt \
        bin:/usr/bin/djvudigital \
        bin:/usr/bin/djvudump \
        bin:/usr/bin/djvuextract \
        bin:/usr/bin/djvumake \
        bin:/usr/bin/djvups \
        bin:/usr/bin/djvused \
        bin:/usr/bin/djvuserve \
        bin:/usr/bin/djvutoxml \
        bin:/usr/bin/djvutxt \
        bin:/usr/bin/djvuxmlparser
    pkgsweep_package dmidecode \
        bin:/usr/bin/dmidecode
    pkgsweep_package docbook2x \
        bin:/usr/bin/db2x_docbook2man \
        bin:/usr/bin/db2x_docbook2texi \
        bin:/usr/bin/db2x_manxml \
        bin:/usr/bin/db2x_texixml \
        bin:/usr/bin/db2x_xsltproc \
        bin:/usr/bin/sgml2xml-isoent \
        bin:/usr/bin/utf8trans
    pkgsweep_package dos2unix \
        bin:/usr/bin/dos2unix \
        bin:/usr/bin/mac2unix \
        bin:/usr/bin/unix2dos \
        bin:/usr/bin/unix2mac
    pkgsweep_package doxygen \
        bin:/usr/bin/doxygen
    pkgsweep_package dpdk-tools \
        bin:/usr/bin/dpdk-cmdline-gen.py \
        bin:/usr/bin/dpdk-devbind.py \
        bin:/usr/bin/dpdk-dumpcap \
        bin:/usr/bin/dpdk-fips_validation \
        bin:/usr/bin/dpdk-graph \
        bin:/usr/bin/dpdk-hugepages.py \
        bin:/usr/bin/dpdk-pdump \
        bin:/usr/bin/dpdk-pmdinfo.py \
        bin:/usr/bin/dpdk-rss-flows.py \
        bin:/usr/bin/dpdk-telemetry-exporter.py \
        bin:/usr/bin/dpdk-telemetry-watcher.py \
        bin:/usr/bin/dpdk-telemetry.py \
        bin:/usr/bin/dpdk-test \
        bin:/usr/bin/dpdk-test-acl \
        bin:/usr/bin/dpdk-test-bbdev \
        bin:/usr/bin/dpdk-test-cmdline \
        bin:/usr/bin/dpdk-test-compress-perf \
        bin:/usr/bin/dpdk-test-crypto-perf \
        bin:/usr/bin/dpdk-test-dma-perf \
        bin:/usr/bin/dpdk-test-eventdev \
        bin:/usr/bin/dpdk-test-fib \
        bin:/usr/bin/dpdk-test-flow-perf \
        bin:/usr/bin/dpdk-test-gpudev \
        bin:/usr/bin/dpdk-test-mldev \
        bin:/usr/bin/dpdk-test-regex \
        bin:/usr/bin/dpdk-test-sad \
        bin:/usr/bin/dpdk-test-security-perf \
        bin:/usr/bin/dpdk-validate-bpf
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
