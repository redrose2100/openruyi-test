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
# @Desc      :   包完整性扇扫 sweep-003 第 3 例：覆盖 18 个包（python-av python-bokeh python-cbor2 python-cffsubr python-charset-normalizer python-compreffor python-coverage python-crc32c python-curl-cffi python-cython python-debugpy python-django python-ethtool python-fastavro python-faust-cchardet python-flask python-gdal python-google-auth-oauthlib），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 60 项，unit 0 项）；时间预算 300~480s，本例预估 303s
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
    pkgsweep_package python-av \
        bin:/usr/bin/pyav
    pkgsweep_package python-bokeh \
        bin:/usr/bin/bokeh
    pkgsweep_package python-cbor2 \
        bin:/usr/bin/cbor2
    pkgsweep_package python-cffsubr \
        bin:/usr/bin/cffsubr
    pkgsweep_package python-charset-normalizer \
        bin:/usr/bin/normalizer
    pkgsweep_package python-compreffor \
        bin:/usr/bin/compreffor
    pkgsweep_package python-coverage \
        bin:/usr/bin/coverage \
        bin:/usr/bin/coverage-3 \
        bin:/usr/bin/coverage-3.15 \
        bin:/usr/bin/coverage3
    pkgsweep_package python-crc32c \
        bin:/usr/bin/crc32c
    pkgsweep_package python-curl-cffi \
        bin:/usr/bin/curl-cffi
    pkgsweep_package python-cython \
        bin:/usr/bin/cygdb \
        bin:/usr/bin/cython \
        bin:/usr/bin/cythonize
    pkgsweep_package python-debugpy \
        bin:/usr/bin/debugpy \
        bin:/usr/bin/debugpy-adapter
    pkgsweep_package python-django \
        bin:/usr/bin/django-admin
    pkgsweep_package python-ethtool \
        bin:/usr/bin/pethtool \
        bin:/usr/bin/pifconfig
    pkgsweep_package python-fastavro \
        bin:/usr/bin/fastavro
    pkgsweep_package python-faust-cchardet \
        bin:/usr/bin/cchardetect
    pkgsweep_package python-flask \
        bin:/usr/bin/flask
    pkgsweep_package python-gdal \
        bin:/usr/bin/gdal2tiles \
        bin:/usr/bin/gdal2tiles.py \
        bin:/usr/bin/gdal2xyz \
        bin:/usr/bin/gdal2xyz.py \
        bin:/usr/bin/gdal_calc \
        bin:/usr/bin/gdal_calc.py \
        bin:/usr/bin/gdal_edit \
        bin:/usr/bin/gdal_edit.py \
        bin:/usr/bin/gdal_fillnodata \
        bin:/usr/bin/gdal_fillnodata.py \
        bin:/usr/bin/gdal_merge \
        bin:/usr/bin/gdal_merge.py \
        bin:/usr/bin/gdal_pansharpen \
        bin:/usr/bin/gdal_pansharpen.py \
        bin:/usr/bin/gdal_polygonize \
        bin:/usr/bin/gdal_polygonize.py \
        bin:/usr/bin/gdal_proximity \
        bin:/usr/bin/gdal_proximity.py \
        bin:/usr/bin/gdal_retile \
        bin:/usr/bin/gdal_retile.py \
        bin:/usr/bin/gdal_sieve \
        bin:/usr/bin/gdal_sieve.py \
        bin:/usr/bin/gdalattachpct \
        bin:/usr/bin/gdalattachpct.py \
        bin:/usr/bin/gdalcompare \
        bin:/usr/bin/gdalcompare.py \
        bin:/usr/bin/gdalmove \
        bin:/usr/bin/gdalmove.py \
        bin:/usr/bin/ogr_layer_algebra \
        bin:/usr/bin/ogr_layer_algebra.py \
        bin:/usr/bin/ogrmerge \
        bin:/usr/bin/ogrmerge.py \
        bin:/usr/bin/pct2rgb \
        bin:/usr/bin/pct2rgb.py \
        bin:/usr/bin/rgb2pct \
        bin:/usr/bin/rgb2pct.py
    pkgsweep_package python-google-auth-oauthlib \
        bin:/usr/bin/google-oauthlib-tool
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
