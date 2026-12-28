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
# @Desc      :   包完整性扇扫 sweep-003 第 20 例：覆盖 19 个包（python-fmf python-fontmake python-freecell-solver python-ftfy python-gguf python-glad2 python-glyphslib python-griffecli python-gunicorn python-hatch-fancy-pypi-readme python-hatch-jupyter-builder python-hf-gradio python-hjson python-httpx2 python-icalendar python-identify python-inscriptis python-invoke python-ipdb），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 19（bin 27 项，unit 0 项）；时间预算 300~480s，本例预估 310s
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
    pkgsweep_package python-fmf \
        bin:/usr/bin/fmf
    pkgsweep_package python-fontmake \
        bin:/usr/bin/fontmake
    pkgsweep_package python-freecell-solver \
        bin:/usr/bin/freecell_solver
    pkgsweep_package python-ftfy \
        bin:/usr/bin/ftfy
    pkgsweep_package python-gguf \
        bin:/usr/bin/gguf-convert-endian \
        bin:/usr/bin/gguf-dump \
        bin:/usr/bin/gguf-editor-gui \
        bin:/usr/bin/gguf-new-metadata \
        bin:/usr/bin/gguf-set-metadata
    pkgsweep_package python-glad2 \
        bin:/usr/bin/glad
    pkgsweep_package python-glyphslib \
        bin:/usr/bin/glyphs2ufo \
        bin:/usr/bin/ufo2glyphs
    pkgsweep_package python-griffecli \
        bin:/usr/bin/griffecli
    pkgsweep_package python-gunicorn \
        bin:/usr/bin/gunicorn \
        bin:/usr/bin/gunicornc
    pkgsweep_package python-hatch-fancy-pypi-readme \
        bin:/usr/bin/hatch-fancy-pypi-readme
    pkgsweep_package python-hatch-jupyter-builder \
        bin:/usr/bin/hatch-jupyter-builder
    pkgsweep_package python-hf-gradio \
        bin:/usr/bin/hf-gradio
    pkgsweep_package python-hjson \
        bin:/usr/bin/hjson
    pkgsweep_package python-httpx2 \
        bin:/usr/bin/httpx2
    pkgsweep_package python-icalendar \
        bin:/usr/bin/icalendar
    pkgsweep_package python-identify \
        bin:/usr/bin/identify-cli
    pkgsweep_package python-inscriptis \
        bin:/usr/bin/inscript \
        bin:/usr/bin/inscriptis-api
    pkgsweep_package python-invoke \
        bin:/usr/bin/inv \
        bin:/usr/bin/invoke
    pkgsweep_package python-ipdb \
        bin:/usr/bin/ipdb3
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
