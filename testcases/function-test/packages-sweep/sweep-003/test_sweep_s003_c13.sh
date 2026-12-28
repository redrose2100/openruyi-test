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
# @Desc      :   包完整性扇扫 sweep-003 第 13 例：覆盖 18 个包（vdo-support virglrenderer-test-server virt-what virtiofsd vkmark vkpeak vlc vmaf vorbis-tools vte-tools vulkan-tools wabt wavpack wayback waybar wayland-utils weston-demo whois），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 78 项，unit 0 项）；时间预算 300~480s，本例预估 305s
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
    pkgsweep_package vdo-support \
        bin:/usr/bin/adaptlvm \
        bin:/usr/bin/vdoaudit \
        bin:/usr/bin/vdodebugmetadata \
        bin:/usr/bin/vdodumpblockmap \
        bin:/usr/bin/vdodumpmetadata \
        bin:/usr/bin/vdolistmetadata \
        bin:/usr/bin/vdoreadonly \
        bin:/usr/bin/vdorecover
    pkgsweep_package virglrenderer-test-server \
        bin:/usr/bin/virgl_test_server
    pkgsweep_package virt-what \
        bin:/usr/bin/virt-what \
        bin:/usr/bin/virt-what-cvm
    pkgsweep_package virtiofsd \
        bin:/usr/bin/virtiofsd
    pkgsweep_package vkmark \
        bin:/usr/bin/vkmark
    pkgsweep_package vkpeak \
        bin:/usr/bin/vkpeak
    pkgsweep_package vlc \
        bin:/usr/bin/cvlc \
        bin:/usr/bin/qvlc \
        bin:/usr/bin/rvlc \
        bin:/usr/bin/vlc \
        bin:/usr/bin/vlc-wrapper
    pkgsweep_package vmaf \
        bin:/usr/bin/vmaf
    pkgsweep_package vorbis-tools \
        bin:/usr/bin/oggdec \
        bin:/usr/bin/oggenc \
        bin:/usr/bin/ogginfo \
        bin:/usr/bin/vcut \
        bin:/usr/bin/vorbiscomment
    pkgsweep_package vte-tools \
        bin:/usr/bin/vte-2.91
    pkgsweep_package vulkan-tools \
        bin:/usr/bin/vkcube \
        bin:/usr/bin/vkcubepp \
        bin:/usr/bin/vulkaninfo
    pkgsweep_package wabt \
        bin:/usr/bin/spectest-interp \
        bin:/usr/bin/wasm-decompile \
        bin:/usr/bin/wasm-interp \
        bin:/usr/bin/wasm-objdump \
        bin:/usr/bin/wasm-stats \
        bin:/usr/bin/wasm-strip \
        bin:/usr/bin/wasm-validate \
        bin:/usr/bin/wasm2c \
        bin:/usr/bin/wasm2wat \
        bin:/usr/bin/wast2json \
        bin:/usr/bin/wat-desugar \
        bin:/usr/bin/wat2wasm
    pkgsweep_package wavpack \
        bin:/usr/bin/wavpack \
        bin:/usr/bin/wvgain \
        bin:/usr/bin/wvtag \
        bin:/usr/bin/wvunpack
    pkgsweep_package wayback \
        bin:/usr/bin/Xwayback \
        bin:/usr/bin/wayback-session
    pkgsweep_package waybar \
        bin:/usr/bin/waybar
    pkgsweep_package wayland-utils \
        bin:/usr/bin/wayland-info
    pkgsweep_package weston-demo \
        bin:/usr/bin/weston-calibrator \
        bin:/usr/bin/weston-clickdot \
        bin:/usr/bin/weston-cliptest \
        bin:/usr/bin/weston-constraints \
        bin:/usr/bin/weston-content_protection \
        bin:/usr/bin/weston-dnd \
        bin:/usr/bin/weston-editor \
        bin:/usr/bin/weston-eventdemo \
        bin:/usr/bin/weston-flower \
        bin:/usr/bin/weston-fullscreen \
        bin:/usr/bin/weston-image \
        bin:/usr/bin/weston-multi-resource \
        bin:/usr/bin/weston-presentation-shm \
        bin:/usr/bin/weston-resizor \
        bin:/usr/bin/weston-scaler \
        bin:/usr/bin/weston-simple-damage \
        bin:/usr/bin/weston-simple-dmabuf-egl \
        bin:/usr/bin/weston-simple-dmabuf-feedback \
        bin:/usr/bin/weston-simple-dmabuf-v4l \
        bin:/usr/bin/weston-simple-egl \
        bin:/usr/bin/weston-simple-shm \
        bin:/usr/bin/weston-simple-touch \
        bin:/usr/bin/weston-smoke \
        bin:/usr/bin/weston-stacking \
        bin:/usr/bin/weston-subsurfaces \
        bin:/usr/bin/weston-touch-calibrator \
        bin:/usr/bin/weston-transformed
    pkgsweep_package whois \
        bin:/usr/bin/mkpasswd \
        bin:/usr/bin/whois
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
