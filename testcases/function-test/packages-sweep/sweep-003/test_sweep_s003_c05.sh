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
# @Desc      :   包完整性扇扫 sweep-003 第 5 例：覆盖 17 个包（python-pybase64 python-pybind11-stubgen python-pyiceberg python-pymupdf python-pyqt6 python-schedutils python-scikit-build-core python-setuptools-git-versioning python-sigstore python-sip python-spacy python-sudachipy python-tox python-uv-build python-vllm python-vllm-rocm python-watchfiles），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 17（bin 25 项，unit 0 项）；时间预算 300~480s，本例预估 308s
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
    pkgsweep_package python-pybase64 \
        bin:/usr/bin/pybase64
    pkgsweep_package python-pybind11-stubgen \
        bin:/usr/bin/pybind11-stubgen
    pkgsweep_package python-pyiceberg \
        bin:/usr/bin/pyiceberg
    pkgsweep_package python-pymupdf \
        bin:/usr/bin/pymupdf
    pkgsweep_package python-pyqt6 \
        bin:/usr/bin/pylupdate6 \
        bin:/usr/bin/pyuic6
    pkgsweep_package python-schedutils \
        bin:/usr/bin/pchrt \
        bin:/usr/bin/ptaskset
    pkgsweep_package python-scikit-build-core \
        bin:/usr/bin/scikit-build \
        bin:/usr/bin/scikit-build-core
    pkgsweep_package python-setuptools-git-versioning \
        bin:/usr/bin/setuptools-git-versioning
    pkgsweep_package python-sigstore \
        bin:/usr/bin/sigstore
    pkgsweep_package python-sip \
        bin:/usr/bin/sip-build \
        bin:/usr/bin/sip-distinfo \
        bin:/usr/bin/sip-install \
        bin:/usr/bin/sip-module \
        bin:/usr/bin/sip-sdist \
        bin:/usr/bin/sip-wheel
    pkgsweep_package python-spacy \
        bin:/usr/bin/spacy
    pkgsweep_package python-sudachipy \
        bin:/usr/bin/sudachipy
    pkgsweep_package python-tox \
        bin:/usr/bin/tox
    pkgsweep_package python-uv-build \
        bin:/usr/bin/uv-build
    pkgsweep_package python-vllm \
        bin:/usr/bin/vllm
    pkgsweep_package python-vllm-rocm \
        bin:/usr/bin/vllm
    pkgsweep_package python-watchfiles \
        bin:/usr/bin/watchfiles
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
