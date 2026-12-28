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
# @Desc      :   包完整性扇扫 sweep-002 第 4 例：覆盖 18 个包（gi-docgen gimp glew glibc-extra glibc-utils glmark2 glow glslang gnulib gnupg-scdaemon gnutls go go-codecgen go-md2man go-toml gohai gojq gperf），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 50 项，unit 0 项）；时间预算 300~480s，本例预估 315s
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
    pkgsweep_package gi-docgen \
        bin:/usr/bin/gi-docgen
    pkgsweep_package gimp \
        bin:/usr/bin/gimp \
        bin:/usr/bin/gimp-3 \
        bin:/usr/bin/gimp-3.2 \
        bin:/usr/bin/gimp-console \
        bin:/usr/bin/gimp-console-3 \
        bin:/usr/bin/gimp-console-3.2 \
        bin:/usr/bin/gimp-script-fu-interpreter-3.0 \
        bin:/usr/bin/gimp-test-clipboard \
        bin:/usr/bin/gimp-test-clipboard-3 \
        bin:/usr/bin/gimp-test-clipboard-3.2
    pkgsweep_package glew \
        bin:/usr/bin/glewinfo \
        bin:/usr/bin/visualinfo
    pkgsweep_package glibc-extra \
        bin:/usr/bin/makedb
    pkgsweep_package glibc-utils \
        bin:/usr/bin/mtrace \
        bin:/usr/bin/pcprofiledump \
        bin:/usr/bin/pldd \
        bin:/usr/bin/sotruss \
        bin:/usr/bin/xtrace
    pkgsweep_package glmark2 \
        bin:/usr/bin/glmark2 \
        bin:/usr/bin/glmark2-drm \
        bin:/usr/bin/glmark2-egl \
        bin:/usr/bin/glmark2-es2 \
        bin:/usr/bin/glmark2-es2-drm \
        bin:/usr/bin/glmark2-es2-gbm \
        bin:/usr/bin/glmark2-es2-wayland \
        bin:/usr/bin/glmark2-gbm \
        bin:/usr/bin/glmark2-wayland
    pkgsweep_package glow \
        bin:/usr/bin/glow
    pkgsweep_package glslang \
        bin:/usr/bin/glslang \
        bin:/usr/bin/glslangValidator
    pkgsweep_package gnulib \
        bin:/usr/bin/check-module
    pkgsweep_package gnupg-scdaemon \
        bin:/usr/bin/gpg-card
    pkgsweep_package gnutls \
        bin:/usr/bin/certtool \
        bin:/usr/bin/gnutls-cli \
        bin:/usr/bin/gnutls-cli-debug \
        bin:/usr/bin/gnutls-serv \
        bin:/usr/bin/ocsptool \
        bin:/usr/bin/p11tool \
        bin:/usr/bin/psktool
    pkgsweep_package go \
        bin:/usr/bin/go \
        bin:/usr/bin/gofmt
    pkgsweep_package go-codecgen \
        bin:/usr/bin/codecgen
    pkgsweep_package go-md2man \
        bin:/usr/bin/go-md2man
    pkgsweep_package go-toml \
        bin:/usr/bin/jsontoml \
        bin:/usr/bin/tomljson \
        bin:/usr/bin/tomll
    pkgsweep_package gohai \
        bin:/usr/bin/gohai
    pkgsweep_package gojq \
        bin:/usr/bin/gojq
    pkgsweep_package gperf \
        bin:/usr/bin/gperf
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
