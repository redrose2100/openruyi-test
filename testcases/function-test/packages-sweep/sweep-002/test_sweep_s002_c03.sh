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
# @Desc      :   包完整性扇扫 sweep-002 第 3 例：覆盖 17 个包（gcab gcc-fortran gcc-go gcc16-c++ gcc16-fortran gcc16-go gcc16-m2 gd gdal gdb gdb-gdbserver gegl-tools genext2fs genimage gettext-tools gflags ghostscript），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 17（bin 110 项，unit 0 项）；时间预算 300~480s，本例预估 318s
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
    pkgsweep_package gcab \
        bin:/usr/bin/gcab
    pkgsweep_package gcc-fortran \
        bin:/usr/bin/gfortran
    pkgsweep_package gcc-go \
        bin:/usr/bin/gccgo \
        bin:/usr/bin/go \
        bin:/usr/bin/gofmt
    pkgsweep_package gcc16-c++ \
        bin:/usr/bin/g++-16
    pkgsweep_package gcc16-fortran \
        bin:/usr/bin/gfortran-16
    pkgsweep_package gcc16-go \
        bin:/usr/bin/gccgo-16 \
        bin:/usr/bin/go-16 \
        bin:/usr/bin/gofmt-16
    pkgsweep_package gcc16-m2 \
        bin:/usr/bin/gm2-16
    pkgsweep_package gd \
        bin:/usr/bin/annotate \
        bin:/usr/bin/bdftogd \
        bin:/usr/bin/gd2copypal \
        bin:/usr/bin/gd2togif \
        bin:/usr/bin/gd2topng \
        bin:/usr/bin/gdcmpgif \
        bin:/usr/bin/gdparttopng \
        bin:/usr/bin/gdtopng \
        bin:/usr/bin/giftogd2 \
        bin:/usr/bin/pngtogd \
        bin:/usr/bin/pngtogd2 \
        bin:/usr/bin/webpng
    pkgsweep_package gdal \
        bin:/usr/bin/gdal \
        bin:/usr/bin/gdal_contour \
        bin:/usr/bin/gdal_create \
        bin:/usr/bin/gdal_footprint \
        bin:/usr/bin/gdal_grid \
        bin:/usr/bin/gdal_rasterize \
        bin:/usr/bin/gdal_translate \
        bin:/usr/bin/gdal_viewshed \
        bin:/usr/bin/gdaladdo \
        bin:/usr/bin/gdalbuildvrt \
        bin:/usr/bin/gdaldem \
        bin:/usr/bin/gdalenhance \
        bin:/usr/bin/gdalinfo \
        bin:/usr/bin/gdallocationinfo \
        bin:/usr/bin/gdalmanage \
        bin:/usr/bin/gdalmdiminfo \
        bin:/usr/bin/gdalmdimtranslate \
        bin:/usr/bin/gdalsrsinfo \
        bin:/usr/bin/gdaltindex \
        bin:/usr/bin/gdaltransform \
        bin:/usr/bin/gdalwarp \
        bin:/usr/bin/gnmanalyse \
        bin:/usr/bin/gnmmanage \
        bin:/usr/bin/nearblack \
        bin:/usr/bin/ogr2ogr \
        bin:/usr/bin/ogrinfo \
        bin:/usr/bin/ogrlineref \
        bin:/usr/bin/ogrtindex \
        bin:/usr/bin/sozip
    pkgsweep_package gdb \
        bin:/usr/bin/gcore \
        bin:/usr/bin/gdb \
        bin:/usr/bin/gdb-add-index \
        bin:/usr/bin/gstack \
        bin:/usr/bin/pstack
    pkgsweep_package gdb-gdbserver \
        bin:/usr/bin/gdbserver
    pkgsweep_package gegl-tools \
        bin:/usr/bin/gegl \
        bin:/usr/bin/gegl-imgcmp
    pkgsweep_package genext2fs \
        bin:/usr/bin/genext2fs
    pkgsweep_package genimage \
        bin:/usr/bin/genimage
    pkgsweep_package gettext-tools \
        bin:/usr/bin/autopoint \
        bin:/usr/bin/gettextize \
        bin:/usr/bin/msgattrib \
        bin:/usr/bin/msgcat \
        bin:/usr/bin/msgcmp \
        bin:/usr/bin/msgcomm \
        bin:/usr/bin/msgconv \
        bin:/usr/bin/msgen \
        bin:/usr/bin/msgexec \
        bin:/usr/bin/msgfilter \
        bin:/usr/bin/msgfmt \
        bin:/usr/bin/msggrep \
        bin:/usr/bin/msginit \
        bin:/usr/bin/msgmerge \
        bin:/usr/bin/msgpre \
        bin:/usr/bin/msgunfmt \
        bin:/usr/bin/msguniq \
        bin:/usr/bin/po-fetch \
        bin:/usr/bin/printf_gettext \
        bin:/usr/bin/printf_ngettext \
        bin:/usr/bin/recode-sr-latin \
        bin:/usr/bin/spit \
        bin:/usr/bin/xgettext
    pkgsweep_package gflags \
        bin:/usr/bin/gflags_completions.sh
    pkgsweep_package ghostscript \
        bin:/usr/bin/eps2eps \
        bin:/usr/bin/ghostscript \
        bin:/usr/bin/gs \
        bin:/usr/bin/gsbj \
        bin:/usr/bin/gsdj \
        bin:/usr/bin/gsdj500 \
        bin:/usr/bin/gslj \
        bin:/usr/bin/gslp \
        bin:/usr/bin/gsnd \
        bin:/usr/bin/pdf2dsc \
        bin:/usr/bin/pdf2ps \
        bin:/usr/bin/pf2afm \
        bin:/usr/bin/pfbtopfa \
        bin:/usr/bin/pphs \
        bin:/usr/bin/printafm \
        bin:/usr/bin/ps2ascii \
        bin:/usr/bin/ps2epsi \
        bin:/usr/bin/ps2pdf \
        bin:/usr/bin/ps2pdf12 \
        bin:/usr/bin/ps2pdf13 \
        bin:/usr/bin/ps2pdf14 \
        bin:/usr/bin/ps2pdfwr \
        bin:/usr/bin/ps2ps \
        bin:/usr/bin/ps2ps2
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
