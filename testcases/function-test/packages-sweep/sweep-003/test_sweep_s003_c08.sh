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
# @Desc      :   包完整性扇扫 sweep-003 第 8 例：覆盖 18 个包（scdoc scons sddm-kcm seastar sequoia-chameleon-gnupg sequoia-git sequoia-policy-config sequoia-sop sequoia-sq sequoia-sqv serf setools-console setools-console-analyses sfwbar shaderc sharutils simdutf-tools slibtool），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 51 项，unit 0 项）；时间预算 300~480s，本例预估 303s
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
    pkgsweep_package scdoc \
        bin:/usr/bin/scdoc
    pkgsweep_package scons \
        bin:/usr/bin/scons \
        bin:/usr/bin/scons-configure-cache \
        bin:/usr/bin/sconsign
    pkgsweep_package sddm-kcm \
        bin:/usr/bin/sddmthemeinstaller
    pkgsweep_package seastar \
        bin:/usr/bin/seastar-json2code.py
    pkgsweep_package sequoia-chameleon-gnupg \
        bin:/usr/bin/gpg-sq \
        bin:/usr/bin/gpgv-sq
    pkgsweep_package sequoia-git \
        bin:/usr/bin/sq-git
    pkgsweep_package sequoia-policy-config \
        bin:/usr/bin/sequoia-policy-config-check
    pkgsweep_package sequoia-sop \
        bin:/usr/bin/sqop \
        bin:/usr/bin/sqopv
    pkgsweep_package sequoia-sq \
        bin:/usr/bin/sq
    pkgsweep_package sequoia-sqv \
        bin:/usr/bin/sqv
    pkgsweep_package serf \
        bin:/usr/bin/serf
    pkgsweep_package setools-console \
        bin:/usr/bin/sechecker \
        bin:/usr/bin/sediff \
        bin:/usr/bin/seinfo \
        bin:/usr/bin/sesearch
    pkgsweep_package setools-console-analyses \
        bin:/usr/bin/sedta \
        bin:/usr/bin/seinfoflow
    pkgsweep_package sfwbar \
        bin:/usr/bin/sfwbar
    pkgsweep_package shaderc \
        bin:/usr/bin/glslc
    pkgsweep_package sharutils \
        bin:/usr/bin/shar \
        bin:/usr/bin/unshar \
        bin:/usr/bin/uudecode \
        bin:/usr/bin/uuencode
    pkgsweep_package simdutf-tools \
        bin:/usr/bin/fastbase64 \
        bin:/usr/bin/fastbase64.coreutils \
        bin:/usr/bin/sutf
    pkgsweep_package slibtool \
        bin:/usr/bin/clibtool \
        bin:/usr/bin/clibtool-ar \
        bin:/usr/bin/clibtool-shared \
        bin:/usr/bin/clibtool-static \
        bin:/usr/bin/dclibtool \
        bin:/usr/bin/dclibtool-ar \
        bin:/usr/bin/dclibtool-shared \
        bin:/usr/bin/dclibtool-static \
        bin:/usr/bin/dlibtool \
        bin:/usr/bin/dlibtool-ar \
        bin:/usr/bin/dlibtool-shared \
        bin:/usr/bin/dlibtool-static \
        bin:/usr/bin/rclibtool \
        bin:/usr/bin/rdclibtool \
        bin:/usr/bin/rdlibtool \
        bin:/usr/bin/rlibtool \
        bin:/usr/bin/slibtool \
        bin:/usr/bin/slibtool-ar \
        bin:/usr/bin/slibtool-shared \
        bin:/usr/bin/slibtool-static \
        bin:/usr/bin/slibtoolize
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
