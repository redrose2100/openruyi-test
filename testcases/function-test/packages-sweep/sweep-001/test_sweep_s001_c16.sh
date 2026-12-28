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
# @Desc      :   包完整性扇扫 sweep-001 第 16 例：覆盖 18 个包（cargo-c cbc cbindgen cc-switch-cli ccache ccache-swig cdparanoia cfitsio cgctl chafa checkpolicy chkconfig chroma chrpath cifs-utils cifs-utils-info clang-analyzer clang-tools-extra），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 58 项，unit 0 项）；时间预算 300~480s，本例预估 306s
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
    pkgsweep_package cargo-c \
        bin:/usr/bin/cargo-capi \
        bin:/usr/bin/cargo-cbuild \
        bin:/usr/bin/cargo-cinstall \
        bin:/usr/bin/cargo-ctest
    pkgsweep_package cbc \
        bin:/usr/bin/cbc
    pkgsweep_package cbindgen \
        bin:/usr/bin/cbindgen
    pkgsweep_package cc-switch-cli \
        bin:/usr/bin/cc-switch
    pkgsweep_package ccache \
        bin:/usr/bin/ccache
    pkgsweep_package ccache-swig \
        bin:/usr/bin/ccache-swig
    pkgsweep_package cdparanoia \
        bin:/usr/bin/cdparanoia
    pkgsweep_package cfitsio \
        bin:/usr/bin/cookbook \
        bin:/usr/bin/fitscopy \
        bin:/usr/bin/fitsverify \
        bin:/usr/bin/fpack \
        bin:/usr/bin/funpack \
        bin:/usr/bin/imcopy \
        bin:/usr/bin/smem \
        bin:/usr/bin/speed
    pkgsweep_package cgctl \
        bin:/usr/bin/cgctl
    pkgsweep_package chafa \
        bin:/usr/bin/chafa
    pkgsweep_package checkpolicy \
        bin:/usr/bin/checkmodule \
        bin:/usr/bin/checkpolicy \
        bin:/usr/bin/sedismod \
        bin:/usr/bin/sedispol
    pkgsweep_package chkconfig \
        bin:/usr/bin/chkconfig \
        bin:/usr/bin/ntsysv
    pkgsweep_package chroma \
        bin:/usr/bin/chroma
    pkgsweep_package chrpath \
        bin:/usr/bin/chrpath
    pkgsweep_package cifs-utils \
        bin:/usr/bin/cifs.upcall \
        bin:/usr/bin/cifscreds \
        bin:/usr/bin/mount.cifs \
        bin:/usr/bin/mount.smb3
    pkgsweep_package cifs-utils-info \
        bin:/usr/bin/smb2-quota \
        bin:/usr/bin/smbinfo
    pkgsweep_package clang-analyzer \
        bin:/usr/bin/analyze-build \
        bin:/usr/bin/intercept-build \
        bin:/usr/bin/scan-build \
        bin:/usr/bin/scan-build-py \
        bin:/usr/bin/scan-view
    pkgsweep_package clang-tools-extra \
        bin:/usr/bin/clang-apply-replacements \
        bin:/usr/bin/clang-change-namespace \
        bin:/usr/bin/clang-check \
        bin:/usr/bin/clang-doc \
        bin:/usr/bin/clang-format \
        bin:/usr/bin/clang-format-diff \
        bin:/usr/bin/clang-include-cleaner \
        bin:/usr/bin/clang-include-fixer \
        bin:/usr/bin/clang-move \
        bin:/usr/bin/clang-offload-bundler \
        bin:/usr/bin/clang-offload-packager \
        bin:/usr/bin/clang-query \
        bin:/usr/bin/clang-refactor \
        bin:/usr/bin/clang-reorder-fields \
        bin:/usr/bin/clang-repl \
        bin:/usr/bin/clang-tidy \
        bin:/usr/bin/clangd \
        bin:/usr/bin/git-clang-format \
        bin:/usr/bin/run-clang-tidy
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
