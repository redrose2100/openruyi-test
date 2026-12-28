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
# @Desc      :   包完整性扇扫 sweep-002 第 5 例：覆盖 16 个包（gpsd-clients gpsd-xclients graphite2 graphviz grim groff groff-base groff-perl gsasl gsl gsm gtkgreet gum hdf5 help2man hipcub-test），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 16（bin 186 项，unit 0 项）；时间预算 300~480s，本例预估 325s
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
    pkgsweep_package gpsd-clients \
        bin:/usr/bin/cgps \
        bin:/usr/bin/gegps \
        bin:/usr/bin/gps2udp \
        bin:/usr/bin/gpscat \
        bin:/usr/bin/gpscsv \
        bin:/usr/bin/gpsdebuginfo \
        bin:/usr/bin/gpsdecode \
        bin:/usr/bin/gpsfake \
        bin:/usr/bin/gpslogntp \
        bin:/usr/bin/gpspipe \
        bin:/usr/bin/gpsplot \
        bin:/usr/bin/gpsprof \
        bin:/usr/bin/gpsrinex \
        bin:/usr/bin/gpssnmp \
        bin:/usr/bin/gpssubframe \
        bin:/usr/bin/gpxlogger \
        bin:/usr/bin/lcdgps \
        bin:/usr/bin/ubxtool \
        bin:/usr/bin/zerk
    pkgsweep_package gpsd-xclients \
        bin:/usr/bin/xgps \
        bin:/usr/bin/xgpsspeed
    pkgsweep_package graphite2 \
        bin:/usr/bin/gr2fonttest
    pkgsweep_package graphviz \
        bin:/usr/bin/acyclic \
        bin:/usr/bin/bcomps \
        bin:/usr/bin/ccomps \
        bin:/usr/bin/circo \
        bin:/usr/bin/cluster \
        bin:/usr/bin/diffimg \
        bin:/usr/bin/dijkstra \
        bin:/usr/bin/dot \
        bin:/usr/bin/dot2gxl \
        bin:/usr/bin/dot_sandbox \
        bin:/usr/bin/edgepaint \
        bin:/usr/bin/fdp \
        bin:/usr/bin/gc \
        bin:/usr/bin/gml2gv \
        bin:/usr/bin/graphml2gv \
        bin:/usr/bin/gv2gml \
        bin:/usr/bin/gv2gxl \
        bin:/usr/bin/gvcolor \
        bin:/usr/bin/gvgen \
        bin:/usr/bin/gvmap \
        bin:/usr/bin/gvmap.sh \
        bin:/usr/bin/gvpack \
        bin:/usr/bin/gvpr \
        bin:/usr/bin/gxl2dot \
        bin:/usr/bin/gxl2gv \
        bin:/usr/bin/mm2gv \
        bin:/usr/bin/neato \
        bin:/usr/bin/nop \
        bin:/usr/bin/osage \
        bin:/usr/bin/patchwork \
        bin:/usr/bin/prune \
        bin:/usr/bin/sccmap \
        bin:/usr/bin/sfdp \
        bin:/usr/bin/tred \
        bin:/usr/bin/twopi \
        bin:/usr/bin/unflatten \
        bin:/usr/bin/vimdot
    pkgsweep_package grim \
        bin:/usr/bin/grim
    pkgsweep_package groff \
        bin:/usr/bin/addftinfo \
        bin:/usr/bin/eqn2graph \
        bin:/usr/bin/gdiffmk \
        bin:/usr/bin/gindxbib \
        bin:/usr/bin/glookbib \
        bin:/usr/bin/grap2graph \
        bin:/usr/bin/grefer \
        bin:/usr/bin/grn \
        bin:/usr/bin/grodvi \
        bin:/usr/bin/grolbp \
        bin:/usr/bin/grolj4 \
        bin:/usr/bin/hpftodit \
        bin:/usr/bin/indxbib \
        bin:/usr/bin/lkbib \
        bin:/usr/bin/lookbib \
        bin:/usr/bin/pfbtops \
        bin:/usr/bin/pic2graph \
        bin:/usr/bin/refer \
        bin:/usr/bin/tfmtodit
    pkgsweep_package groff-base \
        bin:/usr/bin/eqn \
        bin:/usr/bin/geqn \
        bin:/usr/bin/gneqn \
        bin:/usr/bin/gnroff \
        bin:/usr/bin/gpic \
        bin:/usr/bin/groff \
        bin:/usr/bin/grops \
        bin:/usr/bin/grotty \
        bin:/usr/bin/gsoelim \
        bin:/usr/bin/gtbl \
        bin:/usr/bin/gtroff \
        bin:/usr/bin/neqn \
        bin:/usr/bin/nroff \
        bin:/usr/bin/pic \
        bin:/usr/bin/post-grohtml \
        bin:/usr/bin/pre-grohtml \
        bin:/usr/bin/preconv \
        bin:/usr/bin/soelim \
        bin:/usr/bin/soelim.groff \
        bin:/usr/bin/tbl \
        bin:/usr/bin/troff \
        bin:/usr/bin/zsoelim
    pkgsweep_package groff-perl \
        bin:/usr/bin/afmtodit \
        bin:/usr/bin/chem \
        bin:/usr/bin/glilypond \
        bin:/usr/bin/gperl \
        bin:/usr/bin/gpinyin \
        bin:/usr/bin/grog \
        bin:/usr/bin/gropdf \
        bin:/usr/bin/mmroff \
        bin:/usr/bin/pdfmom
    pkgsweep_package gsasl \
        bin:/usr/bin/gsasl
    pkgsweep_package gsl \
        bin:/usr/bin/gsl-histogram \
        bin:/usr/bin/gsl-randist
    pkgsweep_package gsm \
        bin:/usr/bin/tcat \
        bin:/usr/bin/toast \
        bin:/usr/bin/untoast
    pkgsweep_package gtkgreet \
        bin:/usr/bin/gtkgreet
    pkgsweep_package gum \
        bin:/usr/bin/gum
    pkgsweep_package hdf5 \
        bin:/usr/bin/h5clear \
        bin:/usr/bin/h5copy \
        bin:/usr/bin/h5debug \
        bin:/usr/bin/h5delete \
        bin:/usr/bin/h5diff \
        bin:/usr/bin/h5dump \
        bin:/usr/bin/h5format_convert \
        bin:/usr/bin/h5import \
        bin:/usr/bin/h5jam \
        bin:/usr/bin/h5ls \
        bin:/usr/bin/h5mkgrp \
        bin:/usr/bin/h5perf_serial \
        bin:/usr/bin/h5repack \
        bin:/usr/bin/h5repart \
        bin:/usr/bin/h5stat \
        bin:/usr/bin/h5unjam \
        bin:/usr/bin/h5watch
    pkgsweep_package help2man \
        bin:/usr/bin/help2man
    pkgsweep_package hipcub-test \
        bin:/usr/bin/hipcub/CTestTestfile.cmake \
        bin:/usr/bin/test_hipcub_basic \
        bin:/usr/bin/test_hipcub_block_adjacent_difference \
        bin:/usr/bin/test_hipcub_block_discontinuity \
        bin:/usr/bin/test_hipcub_block_exchange \
        bin:/usr/bin/test_hipcub_block_histogram \
        bin:/usr/bin/test_hipcub_block_load_store \
        bin:/usr/bin/test_hipcub_block_merge_sort \
        bin:/usr/bin/test_hipcub_block_radix_rank \
        bin:/usr/bin/test_hipcub_block_radix_sort \
        bin:/usr/bin/test_hipcub_block_reduce \
        bin:/usr/bin/test_hipcub_block_run_length_decode \
        bin:/usr/bin/test_hipcub_block_scan \
        bin:/usr/bin/test_hipcub_block_shuffle \
        bin:/usr/bin/test_hipcub_caching_device_allocator \
        bin:/usr/bin/test_hipcub_device_adjacent_difference \
        bin:/usr/bin/test_hipcub_device_copy \
        bin:/usr/bin/test_hipcub_device_for \
        bin:/usr/bin/test_hipcub_device_histogram \
        bin:/usr/bin/test_hipcub_device_memcpy \
        bin:/usr/bin/test_hipcub_device_merge \
        bin:/usr/bin/test_hipcub_device_merge_sort \
        bin:/usr/bin/test_hipcub_device_partition \
        bin:/usr/bin/test_hipcub_device_radix_sort \
        bin:/usr/bin/test_hipcub_device_reduce \
        bin:/usr/bin/test_hipcub_device_reduce_by_key \
        bin:/usr/bin/test_hipcub_device_run_length_encode \
        bin:/usr/bin/test_hipcub_device_scan \
        bin:/usr/bin/test_hipcub_device_segmented_radix_sort \
        bin:/usr/bin/test_hipcub_device_segmented_reduce \
        bin:/usr/bin/test_hipcub_device_segmented_sort \
        bin:/usr/bin/test_hipcub_device_select \
        bin:/usr/bin/test_hipcub_device_spmv \
        bin:/usr/bin/test_hipcub_device_transform \
        bin:/usr/bin/test_hipcub_grid \
        bin:/usr/bin/test_hipcub_iterators \
        bin:/usr/bin/test_hipcub_no_half_operators \
        bin:/usr/bin/test_hipcub_single_pass_scan_operators \
        bin:/usr/bin/test_hipcub_thread \
        bin:/usr/bin/test_hipcub_thread_operators \
        bin:/usr/bin/test_hipcub_thread_sort \
        bin:/usr/bin/test_hipcub_util_device \
        bin:/usr/bin/test_hipcub_util_ptx \
        bin:/usr/bin/test_hipcub_vector \
        bin:/usr/bin/test_hipcub_warp_exchange \
        bin:/usr/bin/test_hipcub_warp_load \
        bin:/usr/bin/test_hipcub_warp_merge_sort \
        bin:/usr/bin/test_hipcub_warp_reduce \
        bin:/usr/bin/test_hipcub_warp_scan \
        bin:/usr/bin/test_hipcub_warp_store
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
