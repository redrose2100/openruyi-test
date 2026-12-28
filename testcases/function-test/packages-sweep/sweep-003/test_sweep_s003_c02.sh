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
# @Desc      :   包完整性扇扫 sweep-003 第 2 例：覆盖 18 个包（policycoreutils-gui policycoreutils-newrole poppler potrace ppp pprof procmail proj prometheus protobuf-c-compiler prrte psl psl-make-dafsa pv python-afdko python-apache-tvm-ffi python-apsw python-astropy），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 95 项，unit 0 项）；时间预算 300~480s，本例预估 317s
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
    pkgsweep_package policycoreutils-gui \
        bin:/usr/bin/selinux-polgengui \
        bin:/usr/bin/system-config-selinux
    pkgsweep_package policycoreutils-newrole \
        bin:/usr/bin/newrole
    pkgsweep_package poppler \
        bin:/usr/bin/pdfattach \
        bin:/usr/bin/pdfdetach \
        bin:/usr/bin/pdffonts \
        bin:/usr/bin/pdfimages \
        bin:/usr/bin/pdfinfo \
        bin:/usr/bin/pdfseparate \
        bin:/usr/bin/pdfsig \
        bin:/usr/bin/pdftocairo \
        bin:/usr/bin/pdftohtml \
        bin:/usr/bin/pdftoppm \
        bin:/usr/bin/pdftops \
        bin:/usr/bin/pdftotext \
        bin:/usr/bin/pdfunite
    pkgsweep_package potrace \
        bin:/usr/bin/mkbitmap \
        bin:/usr/bin/potrace
    pkgsweep_package ppp \
        bin:/usr/bin/chat \
        bin:/usr/bin/pppd \
        bin:/usr/bin/pppdump \
        bin:/usr/bin/pppoe-discovery \
        bin:/usr/bin/pppstats
    pkgsweep_package pprof \
        bin:/usr/bin/pprof
    pkgsweep_package procmail \
        bin:/usr/bin/formail \
        bin:/usr/bin/lockfile \
        bin:/usr/bin/mailstat \
        bin:/usr/bin/procmail
    pkgsweep_package proj \
        bin:/usr/bin/cct \
        bin:/usr/bin/cs2cs \
        bin:/usr/bin/geod \
        bin:/usr/bin/gie \
        bin:/usr/bin/invgeod \
        bin:/usr/bin/invproj \
        bin:/usr/bin/proj \
        bin:/usr/bin/projinfo \
        bin:/usr/bin/projsync
    pkgsweep_package prometheus \
        bin:/usr/bin/prometheus \
        bin:/usr/bin/promtool
    pkgsweep_package protobuf-c-compiler \
        bin:/usr/bin/protoc-c \
        bin:/usr/bin/protoc-gen-c
    pkgsweep_package prrte \
        bin:/usr/bin/prte \
        bin:/usr/bin/prte_info \
        bin:/usr/bin/prted \
        bin:/usr/bin/prterun \
        bin:/usr/bin/prun \
        bin:/usr/bin/pterm
    pkgsweep_package psl \
        bin:/usr/bin/psl
    pkgsweep_package psl-make-dafsa \
        bin:/usr/bin/psl-make-dafsa
    pkgsweep_package pv \
        bin:/usr/bin/pv
    pkgsweep_package python-afdko \
        bin:/usr/bin/addfeatures \
        bin:/usr/bin/afdko \
        bin:/usr/bin/buildcff2vf \
        bin:/usr/bin/buildmasterotfs \
        bin:/usr/bin/charplot \
        bin:/usr/bin/checkoutlinesufo \
        bin:/usr/bin/comparefamily \
        bin:/usr/bin/detype1 \
        bin:/usr/bin/digiplot \
        bin:/usr/bin/fontplot \
        bin:/usr/bin/fontplot2 \
        bin:/usr/bin/fontsetplot \
        bin:/usr/bin/hintplot \
        bin:/usr/bin/makeinstancesufo \
        bin:/usr/bin/makeotf \
        bin:/usr/bin/makeotfexe \
        bin:/usr/bin/mergefonts \
        bin:/usr/bin/otc2otf \
        bin:/usr/bin/otf2otc \
        bin:/usr/bin/otf2ttf \
        bin:/usr/bin/otfautohint \
        bin:/usr/bin/otfstemhist \
        bin:/usr/bin/rotatefont \
        bin:/usr/bin/sfntdiff \
        bin:/usr/bin/sfntedit \
        bin:/usr/bin/spot \
        bin:/usr/bin/ttfcomponentizer \
        bin:/usr/bin/ttfdecomponentizer \
        bin:/usr/bin/ttxn \
        bin:/usr/bin/tx \
        bin:/usr/bin/type1 \
        bin:/usr/bin/waterfallplot
    pkgsweep_package python-apache-tvm-ffi \
        bin:/usr/bin/tvm-ffi-config \
        bin:/usr/bin/tvm-ffi-stubgen
    pkgsweep_package python-apsw \
        bin:/usr/bin/apsw
    pkgsweep_package python-astropy \
        bin:/usr/bin/fits2bitmap \
        bin:/usr/bin/fitscheck \
        bin:/usr/bin/fitsdiff \
        bin:/usr/bin/fitsheader \
        bin:/usr/bin/fitsinfo \
        bin:/usr/bin/samp_hub \
        bin:/usr/bin/showtable \
        bin:/usr/bin/showtable-astropy \
        bin:/usr/bin/volint \
        bin:/usr/bin/wcslint
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
