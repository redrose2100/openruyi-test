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
# @Desc      :   包完整性扇扫 sweep-002 第 16 例：覆盖 14 个包（mesa-demos minicom minio mkosi mkosi-addon mkosi-initrd mksh mlocate mokutil mold mpg123 mpv msmtp mstflint），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 14（bin 356 项，unit 0 项）；时间预算 300~480s，本例预估 303s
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
    pkgsweep_package mesa-demos \
        bin:/usr/bin/arbfplight \
        bin:/usr/bin/arbfslight \
        bin:/usr/bin/arbocclude \
        bin:/usr/bin/arbocclude2 \
        bin:/usr/bin/array \
        bin:/usr/bin/bezier \
        bin:/usr/bin/bitmap \
        bin:/usr/bin/blinking-teapot \
        bin:/usr/bin/bounce \
        bin:/usr/bin/brick \
        bin:/usr/bin/bump \
        bin:/usr/bin/clear-color \
        bin:/usr/bin/clear-fbo \
        bin:/usr/bin/clear-fbo-scissor \
        bin:/usr/bin/clear-fbo-tex \
        bin:/usr/bin/clear-random \
        bin:/usr/bin/clear-repeat \
        bin:/usr/bin/clear-scissor \
        bin:/usr/bin/clear-undefined \
        bin:/usr/bin/clearspd \
        bin:/usr/bin/convolutions \
        bin:/usr/bin/copypix \
        bin:/usr/bin/createwin \
        bin:/usr/bin/cubemap \
        bin:/usr/bin/cuberender \
        bin:/usr/bin/deriv \
        bin:/usr/bin/dissolve \
        bin:/usr/bin/dlist-begin-call-end \
        bin:/usr/bin/dlist-dangling \
        bin:/usr/bin/dlist-degenerate \
        bin:/usr/bin/dlist-edgeflag \
        bin:/usr/bin/dlist-edgeflag-dangling \
        bin:/usr/bin/dlist-flat-tri \
        bin:/usr/bin/dlist-mat-tri \
        bin:/usr/bin/dlist-recursive-call \
        bin:/usr/bin/dlist-tri-flat-tri \
        bin:/usr/bin/dlist-tri-mat-tri \
        bin:/usr/bin/draw2arrays \
        bin:/usr/bin/drawarrays \
        bin:/usr/bin/drawelements \
        bin:/usr/bin/drawelements-large \
        bin:/usr/bin/drawpix \
        bin:/usr/bin/drawrange \
        bin:/usr/bin/eglgears_wayland \
        bin:/usr/bin/eglgears_x11 \
        bin:/usr/bin/eglinfo \
        bin:/usr/bin/eglkms \
        bin:/usr/bin/egltri_wayland \
        bin:/usr/bin/egltri_x11 \
        bin:/usr/bin/engine \
        bin:/usr/bin/es2_info \
        bin:/usr/bin/es2gears_wayland \
        bin:/usr/bin/es2gears_x11 \
        bin:/usr/bin/es2tri \
        bin:/usr/bin/fbo_firecube \
        bin:/usr/bin/fbotexture \
        bin:/usr/bin/fire \
        bin:/usr/bin/flat-clip \
        bin:/usr/bin/fogcoord \
        bin:/usr/bin/fplight \
        bin:/usr/bin/fragcoord \
        bin:/usr/bin/fs-tri \
        bin:/usr/bin/fslight \
        bin:/usr/bin/fsraytrace \
        bin:/usr/bin/gamma \
        bin:/usr/bin/gearbox \
        bin:/usr/bin/gears \
        bin:/usr/bin/geartrain \
        bin:/usr/bin/geom-outlining-130 \
        bin:/usr/bin/geom-outlining-150 \
        bin:/usr/bin/geom-sprites \
        bin:/usr/bin/geom-stipple-lines \
        bin:/usr/bin/geom-wide-lines \
        bin:/usr/bin/glinfo \
        bin:/usr/bin/gloss \
        bin:/usr/bin/glsync \
        bin:/usr/bin/gltestperf \
        bin:/usr/bin/glthreads \
        bin:/usr/bin/glxcontexts \
        bin:/usr/bin/glxdemo \
        bin:/usr/bin/glxgears \
        bin:/usr/bin/glxgears_fbconfig \
        bin:/usr/bin/glxgears_pixmap \
        bin:/usr/bin/glxheads \
        bin:/usr/bin/glxinfo \
        bin:/usr/bin/glxpbdemo \
        bin:/usr/bin/glxpixmap \
        bin:/usr/bin/glxsnoop \
        bin:/usr/bin/glxswapcontrol \
        bin:/usr/bin/gsraytrace \
        bin:/usr/bin/identity \
        bin:/usr/bin/ipers \
        bin:/usr/bin/isosurf \
        bin:/usr/bin/line \
        bin:/usr/bin/line-clip \
        bin:/usr/bin/line-cull \
        bin:/usr/bin/line-flat \
        bin:/usr/bin/line-smooth \
        bin:/usr/bin/line-stipple-wide \
        bin:/usr/bin/line-userclip \
        bin:/usr/bin/line-userclip-clip \
        bin:/usr/bin/line-userclip-nop \
        bin:/usr/bin/line-userclip-nop-clip \
        bin:/usr/bin/line-wide \
        bin:/usr/bin/line-xor \
        bin:/usr/bin/lineloop \
        bin:/usr/bin/lineloop-clip \
        bin:/usr/bin/lineloop-elts \
        bin:/usr/bin/linestrip \
        bin:/usr/bin/linestrip-clip \
        bin:/usr/bin/linestrip-flat-stipple \
        bin:/usr/bin/linestrip-stipple \
        bin:/usr/bin/linestrip-stipple-wide \
        bin:/usr/bin/linktest \
        bin:/usr/bin/lodbias \
        bin:/usr/bin/long-fixed-func \
        bin:/usr/bin/mandelbrot \
        bin:/usr/bin/manywin \
        bin:/usr/bin/morph3d \
        bin:/usr/bin/multiarb \
        bin:/usr/bin/multictx \
        bin:/usr/bin/multinoise \
        bin:/usr/bin/multitex \
        bin:/usr/bin/noise \
        bin:/usr/bin/noise2 \
        bin:/usr/bin/offset \
        bin:/usr/bin/overlay \
        bin:/usr/bin/paltex \
        bin:/usr/bin/pbdemo \
        bin:/usr/bin/pbinfo \
        bin:/usr/bin/peglgears \
        bin:/usr/bin/pgon-mode \
        bin:/usr/bin/pixeltest \
        bin:/usr/bin/point \
        bin:/usr/bin/point-clip \
        bin:/usr/bin/point-param \
        bin:/usr/bin/point-sprite \
        bin:/usr/bin/point-wide \
        bin:/usr/bin/point-wide-smooth \
        bin:/usr/bin/pointcoord \
        bin:/usr/bin/points \
        bin:/usr/bin/poly \
        bin:/usr/bin/poly-flat \
        bin:/usr/bin/poly-flat-clip \
        bin:/usr/bin/poly-flat-unfilled-clip \
        bin:/usr/bin/poly-unfilled \
        bin:/usr/bin/projtex \
        bin:/usr/bin/quad \
        bin:/usr/bin/quad-clip \
        bin:/usr/bin/quad-clip-all-vertices \
        bin:/usr/bin/quad-clip-nearplane \
        bin:/usr/bin/quad-degenerate \
        bin:/usr/bin/quad-flat \
        bin:/usr/bin/quad-offset-factor \
        bin:/usr/bin/quad-offset-unfilled \
        bin:/usr/bin/quad-offset-units \
        bin:/usr/bin/quad-tex-2d \
        bin:/usr/bin/quad-tex-3d \
        bin:/usr/bin/quad-tex-alpha \
        bin:/usr/bin/quad-tex-pbo \
        bin:/usr/bin/quad-tex-sub \
        bin:/usr/bin/quad-unfilled \
        bin:/usr/bin/quad-unfilled-clip \
        bin:/usr/bin/quad-unfilled-stipple \
        bin:/usr/bin/quads \
        bin:/usr/bin/quadstrip \
        bin:/usr/bin/quadstrip-clip \
        bin:/usr/bin/quadstrip-cont \
        bin:/usr/bin/quadstrip-flat \
        bin:/usr/bin/ray \
        bin:/usr/bin/readpix \
        bin:/usr/bin/readpixels \
        bin:/usr/bin/reflect \
        bin:/usr/bin/renormal \
        bin:/usr/bin/samplers \
        bin:/usr/bin/samplers_array \
        bin:/usr/bin/shadow_sampler \
        bin:/usr/bin/shadowtex \
        bin:/usr/bin/shape \
        bin:/usr/bin/sharedtex \
        bin:/usr/bin/sharedtex_mt \
        bin:/usr/bin/shtest \
        bin:/usr/bin/simplex-noise \
        bin:/usr/bin/singlebuffer \
        bin:/usr/bin/skinning \
        bin:/usr/bin/spectex \
        bin:/usr/bin/stex3d \
        bin:/usr/bin/sub-tex \
        bin:/usr/bin/teapot \
        bin:/usr/bin/terrain \
        bin:/usr/bin/tessdemo \
        bin:/usr/bin/tex-quads \
        bin:/usr/bin/texaaline \
        bin:/usr/bin/texcyl \
        bin:/usr/bin/texdemo1 \
        bin:/usr/bin/texenv \
        bin:/usr/bin/texture_from_pixmap \
        bin:/usr/bin/textures \
        bin:/usr/bin/toyball \
        bin:/usr/bin/tri \
        bin:/usr/bin/tri-2101010 \
        bin:/usr/bin/tri-2101010-dlist \
        bin:/usr/bin/tri-alpha \
        bin:/usr/bin/tri-alpha-tex \
        bin:/usr/bin/tri-array-interleaved \
        bin:/usr/bin/tri-blend \
        bin:/usr/bin/tri-blend-color \
        bin:/usr/bin/tri-blend-max \
        bin:/usr/bin/tri-blend-min \
        bin:/usr/bin/tri-blend-revsub \
        bin:/usr/bin/tri-blend-sub \
        bin:/usr/bin/tri-clear \
        bin:/usr/bin/tri-clip \
        bin:/usr/bin/tri-cull \
        bin:/usr/bin/tri-cull-both \
        bin:/usr/bin/tri-dlist \
        bin:/usr/bin/tri-edgeflag \
        bin:/usr/bin/tri-edgeflag-array \
        bin:/usr/bin/tri-edgeflag-pv \
        bin:/usr/bin/tri-fbo \
        bin:/usr/bin/tri-fbo-tex \
        bin:/usr/bin/tri-fbo-tex-mip \
        bin:/usr/bin/tri-flat \
        bin:/usr/bin/tri-flat-clip \
        bin:/usr/bin/tri-fog \
        bin:/usr/bin/tri-fp \
        bin:/usr/bin/tri-fp-const-imm \
        bin:/usr/bin/tri-lit \
        bin:/usr/bin/tri-lit-material \
        bin:/usr/bin/tri-logicop-none \
        bin:/usr/bin/tri-logicop-xor \
        bin:/usr/bin/tri-mask-tri \
        bin:/usr/bin/tri-multitex-vbo \
        bin:/usr/bin/tri-orig \
        bin:/usr/bin/tri-point-line-clipped \
        bin:/usr/bin/tri-query \
        bin:/usr/bin/tri-repeat \
        bin:/usr/bin/tri-rotate \
        bin:/usr/bin/tri-scissor-tri \
        bin:/usr/bin/tri-square \
        bin:/usr/bin/tri-stencil \
        bin:/usr/bin/tri-stipple \
        bin:/usr/bin/tri-tex \
        bin:/usr/bin/tri-tex-1d \
        bin:/usr/bin/tri-tex-3d \
        bin:/usr/bin/tri-tex-stipple \
        bin:/usr/bin/tri-tri \
        bin:/usr/bin/tri-unfilled \
        bin:/usr/bin/tri-unfilled-clip \
        bin:/usr/bin/tri-unfilled-edgeflag \
        bin:/usr/bin/tri-unfilled-fog \
        bin:/usr/bin/tri-unfilled-point \
        bin:/usr/bin/tri-unfilled-smooth \
        bin:/usr/bin/tri-unfilled-tri \
        bin:/usr/bin/tri-unfilled-tri-lit \
        bin:/usr/bin/tri-unfilled-userclip \
        bin:/usr/bin/tri-unfilled-userclip-stip \
        bin:/usr/bin/tri-userclip \
        bin:/usr/bin/tri-viewport \
        bin:/usr/bin/tri-z \
        bin:/usr/bin/tri-z-9 \
        bin:/usr/bin/tri-z-clip \
        bin:/usr/bin/tri-z-eq \
        bin:/usr/bin/trifan \
        bin:/usr/bin/trifan-flat \
        bin:/usr/bin/trifan-flat-clip \
        bin:/usr/bin/trifan-flat-unfilled-clip \
        bin:/usr/bin/trifan-unfilled \
        bin:/usr/bin/trirast \
        bin:/usr/bin/trispd \
        bin:/usr/bin/tristrip \
        bin:/usr/bin/tristrip-clip \
        bin:/usr/bin/tristrip-flat \
        bin:/usr/bin/tunnel \
        bin:/usr/bin/tunnel2 \
        bin:/usr/bin/twoside \
        bin:/usr/bin/vao_demo \
        bin:/usr/bin/vbo-drawarrays \
        bin:/usr/bin/vbo-drawarrays-2101010 \
        bin:/usr/bin/vbo-drawelements \
        bin:/usr/bin/vbo-drawrange \
        bin:/usr/bin/vbo-noninterleaved \
        bin:/usr/bin/vbo-tri \
        bin:/usr/bin/vert-or-frag-only \
        bin:/usr/bin/vert-tex \
        bin:/usr/bin/vkgears \
        bin:/usr/bin/vp-array \
        bin:/usr/bin/vp-array-hf \
        bin:/usr/bin/vp-array-int \
        bin:/usr/bin/vp-clip \
        bin:/usr/bin/vp-line-clip \
        bin:/usr/bin/vp-tri \
        bin:/usr/bin/vp-tri-cb \
        bin:/usr/bin/vp-tri-cb-pos \
        bin:/usr/bin/vp-tri-cb-tex \
        bin:/usr/bin/vp-tri-imm \
        bin:/usr/bin/vp-tri-invariant \
        bin:/usr/bin/vp-tri-swap \
        bin:/usr/bin/vp-tri-tex \
        bin:/usr/bin/vp-unfilled \
        bin:/usr/bin/vsraytrace \
        bin:/usr/bin/wincopy \
        bin:/usr/bin/winpos \
        bin:/usr/bin/xeglgears \
        bin:/usr/bin/xeglthreads \
        bin:/usr/bin/xfont \
        bin:/usr/bin/xrotfontdemo
    pkgsweep_package minicom \
        bin:/usr/bin/ascii-xfr \
        bin:/usr/bin/minicom \
        bin:/usr/bin/runscript \
        bin:/usr/bin/xminicom
    pkgsweep_package minio \
        bin:/usr/bin/minio
    pkgsweep_package mkosi \
        bin:/usr/bin/mkosi \
        bin:/usr/bin/mkosi-addon \
        bin:/usr/bin/mkosi-initrd \
        bin:/usr/bin/mkosi-sandbox
    pkgsweep_package mkosi-addon \
        bin:/usr/bin/mkosi-addon
    pkgsweep_package mkosi-initrd \
        bin:/usr/bin/mkosi-initrd
    pkgsweep_package mksh \
        bin:/usr/bin/lksh \
        bin:/usr/bin/mksh
    pkgsweep_package mlocate \
        bin:/usr/bin/locate \
        bin:/usr/bin/updatedb
    pkgsweep_package mokutil \
        bin:/usr/bin/mokutil
    pkgsweep_package mold \
        bin:/usr/bin/ld \
        bin:/usr/bin/ld.mold \
        bin:/usr/bin/mold
    pkgsweep_package mpg123 \
        bin:/usr/bin/mpg123 \
        bin:/usr/bin/mpg123-id3dump \
        bin:/usr/bin/mpg123-strip \
        bin:/usr/bin/out123
    pkgsweep_package mpv \
        bin:/usr/bin/mpv
    pkgsweep_package msmtp \
        bin:/usr/bin/msmtp \
        bin:/usr/bin/msmtpd \
        bin:/usr/bin/sendmail
    pkgsweep_package mstflint \
        bin:/usr/bin/mstarchive \
        bin:/usr/bin/mstconfig \
        bin:/usr/bin/mstcongestion \
        bin:/usr/bin/mstdevices_info \
        bin:/usr/bin/mstflint \
        bin:/usr/bin/mstfwctrl \
        bin:/usr/bin/mstfwmanager \
        bin:/usr/bin/mstfwreset \
        bin:/usr/bin/mstfwtrace \
        bin:/usr/bin/mstlink \
        bin:/usr/bin/mstmcra \
        bin:/usr/bin/mstmget_temp \
        bin:/usr/bin/mstmread \
        bin:/usr/bin/mstmtserver \
        bin:/usr/bin/mstmwrite \
        bin:/usr/bin/mstprivhost \
        bin:/usr/bin/mstreg \
        bin:/usr/bin/mstregdump \
        bin:/usr/bin/mstresourcedump \
        bin:/usr/bin/mstresourceparse \
        bin:/usr/bin/msttokengenerator \
        bin:/usr/bin/mstvpd
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
