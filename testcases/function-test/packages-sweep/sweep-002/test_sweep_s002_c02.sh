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
# @Desc      :   包完整性扇扫 sweep-002 第 2 例：覆盖 16 个包（firefox flac flang22 flang23 flang24 flashrom flatbuffers flex fltk fltk-fluid fontforge foot freecell-solver freerdp-server fscryptctl fzf），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 16（bin 59 项，unit 0 项）；时间预算 300~480s，本例预估 305s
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
    pkgsweep_package firefox \
        bin:/usr/bin/firefox
    pkgsweep_package flac \
        bin:/usr/bin/flac \
        bin:/usr/bin/metaflac
    pkgsweep_package flang22 \
        bin:/usr/bin/bbc-22 \
        bin:/usr/bin/f18-parse-demo-22 \
        bin:/usr/bin/fir-lsp-server-22 \
        bin:/usr/bin/fir-opt-22 \
        bin:/usr/bin/flang-22 \
        bin:/usr/bin/flang-new-22 \
        bin:/usr/bin/tco-22
    pkgsweep_package flang23 \
        bin:/usr/bin/bbc-23 \
        bin:/usr/bin/f18-parse-demo-23 \
        bin:/usr/bin/fir-lsp-server-23 \
        bin:/usr/bin/fir-opt-23 \
        bin:/usr/bin/flang-23 \
        bin:/usr/bin/flang-new-23 \
        bin:/usr/bin/tco-23
    pkgsweep_package flang24 \
        bin:/usr/bin/bbc-24 \
        bin:/usr/bin/f18-parse-demo-24 \
        bin:/usr/bin/fir-lsp-server-24 \
        bin:/usr/bin/fir-opt-24 \
        bin:/usr/bin/flang-24 \
        bin:/usr/bin/flang-new-24 \
        bin:/usr/bin/tco-24
    pkgsweep_package flashrom \
        bin:/usr/bin/flashrom
    pkgsweep_package flatbuffers \
        bin:/usr/bin/flatc
    pkgsweep_package flex \
        bin:/usr/bin/flex \
        bin:/usr/bin/flex++
    pkgsweep_package fltk \
        bin:/usr/bin/blocks \
        bin:/usr/bin/checkers \
        bin:/usr/bin/fltk-options \
        bin:/usr/bin/fltk-options-shared \
        bin:/usr/bin/fluid-shared \
        bin:/usr/bin/glpuzzle \
        bin:/usr/bin/sudoku
    pkgsweep_package fltk-fluid \
        bin:/usr/bin/fluid
    pkgsweep_package fontforge \
        bin:/usr/bin/fontforge \
        bin:/usr/bin/fontimage \
        bin:/usr/bin/fontlint \
        bin:/usr/bin/sfddiff
    pkgsweep_package foot \
        bin:/usr/bin/foot \
        bin:/usr/bin/footclient
    pkgsweep_package freecell-solver \
        bin:/usr/bin/dbm-fc-solver \
        bin:/usr/bin/depth-dbm-fc-solver \
        bin:/usr/bin/fc-solve \
        bin:/usr/bin/find-freecell-deal-index.py \
        bin:/usr/bin/freecell-solver-fc-pro-range-solve \
        bin:/usr/bin/freecell-solver-multi-thread-solve \
        bin:/usr/bin/freecell-solver-range-parallel-solve \
        bin:/usr/bin/gen-multiple-pysol-layouts \
        bin:/usr/bin/make_pysol_freecell_board.py \
        bin:/usr/bin/pi-make-microsoft-freecell-board \
        bin:/usr/bin/transpose-freecell-board.py
    pkgsweep_package freerdp-server \
        bin:/usr/bin/freerdp-proxy \
        bin:/usr/bin/freerdp-shadow-cli
    pkgsweep_package fscryptctl \
        bin:/usr/bin/fscryptctl
    pkgsweep_package fzf \
        bin:/usr/bin/fzf \
        bin:/usr/bin/fzf-preview.sh \
        bin:/usr/bin/fzf-tmux
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
