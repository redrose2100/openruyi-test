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
# @Desc      :   包完整性扇扫 sweep-003 第 4 例：覆盖 18 个包（python-gradio python-grpcio-tools python-imagecodecs python-imageio python-jupyter-server python-kernels python-markdown python-markdown-it-py python-maturin python-memray python-mypy python-nab python-numba python-optimum python-optimum-benchmark python-paddlepaddle python-pip python-pipdeptree），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 29 项，unit 0 项）；时间预算 300~480s，本例预估 312s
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
    pkgsweep_package python-gradio \
        bin:/usr/bin/gradio \
        bin:/usr/bin/upload_theme
    pkgsweep_package python-grpcio-tools \
        bin:/usr/bin/python-grpc-tools-protoc
    pkgsweep_package python-imagecodecs \
        bin:/usr/bin/imagecodecs
    pkgsweep_package python-imageio \
        bin:/usr/bin/imageio_download_bin \
        bin:/usr/bin/imageio_remove_bin
    pkgsweep_package python-jupyter-server \
        bin:/usr/bin/jupyter-server
    pkgsweep_package python-kernels \
        bin:/usr/bin/kernels
    pkgsweep_package python-markdown \
        bin:/usr/bin/markdown_py
    pkgsweep_package python-markdown-it-py \
        bin:/usr/bin/markdown-it
    pkgsweep_package python-maturin \
        bin:/usr/bin/maturin
    pkgsweep_package python-memray \
        bin:/usr/bin/memray \
        bin:/usr/bin/memray3.15
    pkgsweep_package python-mypy \
        bin:/usr/bin/dmypy \
        bin:/usr/bin/mypy \
        bin:/usr/bin/mypyc \
        bin:/usr/bin/stubgen \
        bin:/usr/bin/stubtest
    pkgsweep_package python-nab \
        bin:/usr/bin/nab
    pkgsweep_package python-numba \
        bin:/usr/bin/numba
    pkgsweep_package python-optimum \
        bin:/usr/bin/optimum-cli
    pkgsweep_package python-optimum-benchmark \
        bin:/usr/bin/optimum-benchmark
    pkgsweep_package python-paddlepaddle \
        bin:/usr/bin/paddle
    pkgsweep_package python-pip \
        bin:/usr/bin/pip \
        bin:/usr/bin/pip-3 \
        bin:/usr/bin/pip-3.15 \
        bin:/usr/bin/pip3 \
        bin:/usr/bin/pip3.15
    pkgsweep_package python-pipdeptree \
        bin:/usr/bin/pipdeptree
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
