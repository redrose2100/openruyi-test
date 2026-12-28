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
# @Desc      :   包完整性扇扫 sweep-002 第 13 例：覆盖 18 个包（libtool libtracefs libtree libusbmuxd libva-utils libvisio libvpx libwacom-utils libwebp-tools libwpd libwpg libwps libxcvt libxkbcommon-utils libzip libzmf llama-cpp llama-cpp-rocm），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 96 项，unit 0 项）；时间预算 300~480s，本例预估 318s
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
    pkgsweep_package libtool \
        bin:/usr/bin/libtool \
        bin:/usr/bin/libtoolize
    pkgsweep_package libtracefs \
        bin:/usr/bin/sqlhist
    pkgsweep_package libtree \
        bin:/usr/bin/libtree
    pkgsweep_package libusbmuxd \
        bin:/usr/bin/inetcat \
        bin:/usr/bin/iproxy
    pkgsweep_package libva-utils \
        bin:/usr/bin/av1encode \
        bin:/usr/bin/avcenc \
        bin:/usr/bin/avcstreamoutdemo \
        bin:/usr/bin/h264encode \
        bin:/usr/bin/hevcencode \
        bin:/usr/bin/jpegenc \
        bin:/usr/bin/loadjpeg \
        bin:/usr/bin/mpeg2vaenc \
        bin:/usr/bin/mpeg2vldemo \
        bin:/usr/bin/putsurface \
        bin:/usr/bin/putsurface_wayland \
        bin:/usr/bin/sfcsample \
        bin:/usr/bin/vacopy \
        bin:/usr/bin/vainfo \
        bin:/usr/bin/vavpp \
        bin:/usr/bin/vp8enc \
        bin:/usr/bin/vp9enc \
        bin:/usr/bin/vpp3dlut \
        bin:/usr/bin/vppblending \
        bin:/usr/bin/vppchromasitting \
        bin:/usr/bin/vppdenoise \
        bin:/usr/bin/vpphdr_tm \
        bin:/usr/bin/vppscaling_csc \
        bin:/usr/bin/vppscaling_n_out_usrptr \
        bin:/usr/bin/vppsharpness
    pkgsweep_package libvisio \
        bin:/usr/bin/vsd2raw \
        bin:/usr/bin/vsd2text \
        bin:/usr/bin/vsd2xhtml \
        bin:/usr/bin/vss2raw \
        bin:/usr/bin/vss2text \
        bin:/usr/bin/vss2xhtml
    pkgsweep_package libvpx \
        bin:/usr/bin/vpxdec \
        bin:/usr/bin/vpxenc
    pkgsweep_package libwacom-utils \
        bin:/usr/bin/libwacom-list-devices \
        bin:/usr/bin/libwacom-show-stylus
    pkgsweep_package libwebp-tools \
        bin:/usr/bin/cwebp \
        bin:/usr/bin/dwebp \
        bin:/usr/bin/gif2webp \
        bin:/usr/bin/img2webp \
        bin:/usr/bin/webpinfo \
        bin:/usr/bin/webpmux
    pkgsweep_package libwpd \
        bin:/usr/bin/wpd2html \
        bin:/usr/bin/wpd2raw \
        bin:/usr/bin/wpd2text
    pkgsweep_package libwpg \
        bin:/usr/bin/wpg2raw \
        bin:/usr/bin/wpg2svg \
        bin:/usr/bin/wpg2svgbatch.pl
    pkgsweep_package libwps \
        bin:/usr/bin/wks2csv \
        bin:/usr/bin/wks2raw \
        bin:/usr/bin/wks2text \
        bin:/usr/bin/wps2html \
        bin:/usr/bin/wps2raw \
        bin:/usr/bin/wps2text
    pkgsweep_package libxcvt \
        bin:/usr/bin/cvt
    pkgsweep_package libxkbcommon-utils \
        bin:/usr/bin/xkbcli
    pkgsweep_package libzip \
        bin:/usr/bin/zipcmp \
        bin:/usr/bin/zipmerge \
        bin:/usr/bin/ziptool
    pkgsweep_package libzmf \
        bin:/usr/bin/zmf2raw \
        bin:/usr/bin/zmf2svg
    pkgsweep_package llama-cpp \
        bin:/usr/bin/llama \
        bin:/usr/bin/llama-batched-bench \
        bin:/usr/bin/llama-bench \
        bin:/usr/bin/llama-cli \
        bin:/usr/bin/llama-completion \
        bin:/usr/bin/llama-fit-params \
        bin:/usr/bin/llama-gguf-split \
        bin:/usr/bin/llama-imatrix \
        bin:/usr/bin/llama-mtmd-cli \
        bin:/usr/bin/llama-perplexity \
        bin:/usr/bin/llama-quantize \
        bin:/usr/bin/llama-results \
        bin:/usr/bin/llama-server \
        bin:/usr/bin/llama-tokenize \
        bin:/usr/bin/llama-tts
    pkgsweep_package llama-cpp-rocm \
        bin:/usr/bin/llama \
        bin:/usr/bin/llama-batched-bench \
        bin:/usr/bin/llama-bench \
        bin:/usr/bin/llama-cli \
        bin:/usr/bin/llama-completion \
        bin:/usr/bin/llama-fit-params \
        bin:/usr/bin/llama-gguf-split \
        bin:/usr/bin/llama-imatrix \
        bin:/usr/bin/llama-mtmd-cli \
        bin:/usr/bin/llama-perplexity \
        bin:/usr/bin/llama-quantize \
        bin:/usr/bin/llama-results \
        bin:/usr/bin/llama-server \
        bin:/usr/bin/llama-tokenize \
        bin:/usr/bin/llama-tts
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
