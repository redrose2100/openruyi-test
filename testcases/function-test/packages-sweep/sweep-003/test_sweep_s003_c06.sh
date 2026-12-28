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
# @Desc      :   包完整性扇扫 sweep-003 第 6 例：覆盖 18 个包（python-websockets python3-idle qalculate-qt qca qhull qmpbackup qrencode quickshell ragel raptor rasqal rccl rccl-test rdfind re2c recode recutils redland），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 47 项，unit 0 项）；时间预算 300~480s，本例预估 312s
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
    pkgsweep_package python-websockets \
        bin:/usr/bin/websockets
    pkgsweep_package python3-idle \
        bin:/usr/bin/idle \
        bin:/usr/bin/idle3 \
        bin:/usr/bin/idle3.15
    pkgsweep_package qalculate-qt \
        bin:/usr/bin/qalculate-qt
    pkgsweep_package qca \
        bin:/usr/bin/mozcerts-qt6 \
        bin:/usr/bin/qcatool-qt6
    pkgsweep_package qhull \
        bin:/usr/bin/qconvex \
        bin:/usr/bin/qdelaunay \
        bin:/usr/bin/qhalf \
        bin:/usr/bin/qhull \
        bin:/usr/bin/qvoronoi \
        bin:/usr/bin/rbox
    pkgsweep_package qmpbackup \
        bin:/usr/bin/qmpbackup \
        bin:/usr/bin/qmprestore
    pkgsweep_package qrencode \
        bin:/usr/bin/qrencode
    pkgsweep_package quickshell \
        bin:/usr/bin/qs \
        bin:/usr/bin/quickshell
    pkgsweep_package ragel \
        bin:/usr/bin/ragel
    pkgsweep_package raptor \
        bin:/usr/bin/rapper
    pkgsweep_package rasqal \
        bin:/usr/bin/roqet
    pkgsweep_package rccl \
        bin:/usr/bin/rcclras
    pkgsweep_package rccl-test \
        bin:/usr/bin/rccl-UnitTests
    pkgsweep_package rdfind \
        bin:/usr/bin/rdfind
    pkgsweep_package re2c \
        bin:/usr/bin/re2c \
        bin:/usr/bin/re2d \
        bin:/usr/bin/re2go \
        bin:/usr/bin/re2hs \
        bin:/usr/bin/re2js \
        bin:/usr/bin/re2ocaml \
        bin:/usr/bin/re2py \
        bin:/usr/bin/re2rust \
        bin:/usr/bin/re2swift \
        bin:/usr/bin/re2v \
        bin:/usr/bin/re2zig
    pkgsweep_package recode \
        bin:/usr/bin/recode
    pkgsweep_package recutils \
        bin:/usr/bin/csv2rec \
        bin:/usr/bin/rec2csv \
        bin:/usr/bin/recdel \
        bin:/usr/bin/recfix \
        bin:/usr/bin/recfmt \
        bin:/usr/bin/recinf \
        bin:/usr/bin/recins \
        bin:/usr/bin/recsel \
        bin:/usr/bin/recset
    pkgsweep_package redland \
        bin:/usr/bin/rdfproc \
        bin:/usr/bin/redland-db-upgrade
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
