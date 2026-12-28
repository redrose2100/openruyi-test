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
# @Desc      :   包完整性扇扫 sweep-003 第 19 例：覆盖 19 个包（python-cheroot python-cherrypy python-codecarbon python-cookiecutter python-cram python-csvw python-dashscope python-dask python-deepdiff python-deepspeed python-diff-cover python-distributed python-docutils python-dunamai python-editorconfig python-email-validator python-fastapi python-fedora-distro-aliases python-filetype），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 19（bin 47 项，unit 0 项）；时间预算 300~480s，本例预估 315s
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
    pkgsweep_package python-cheroot \
        bin:/usr/bin/cheroot
    pkgsweep_package python-cherrypy \
        bin:/usr/bin/cherryd
    pkgsweep_package python-codecarbon \
        bin:/usr/bin/carbonboard \
        bin:/usr/bin/codecarbon
    pkgsweep_package python-cookiecutter \
        bin:/usr/bin/cookiecutter
    pkgsweep_package python-cram \
        bin:/usr/bin/cram
    pkgsweep_package python-csvw \
        bin:/usr/bin/csvw2datasette \
        bin:/usr/bin/csvw2json \
        bin:/usr/bin/csvw2markdown \
        bin:/usr/bin/csvw2sqlite \
        bin:/usr/bin/csvwdescribe \
        bin:/usr/bin/csvwvalidate
    pkgsweep_package python-dashscope \
        bin:/usr/bin/dashscope
    pkgsweep_package python-dask \
        bin:/usr/bin/dask
    pkgsweep_package python-deepdiff \
        bin:/usr/bin/deep
    pkgsweep_package python-deepspeed \
        bin:/usr/bin/deepspeed \
        bin:/usr/bin/deepspeed.pt \
        bin:/usr/bin/ds \
        bin:/usr/bin/ds_bench \
        bin:/usr/bin/ds_elastic \
        bin:/usr/bin/ds_io \
        bin:/usr/bin/ds_nvme_tune \
        bin:/usr/bin/ds_report \
        bin:/usr/bin/ds_ssh \
        bin:/usr/bin/dsr
    pkgsweep_package python-diff-cover \
        bin:/usr/bin/diff-cover \
        bin:/usr/bin/diff-quality
    pkgsweep_package python-distributed \
        bin:/usr/bin/dask-scheduler \
        bin:/usr/bin/dask-ssh \
        bin:/usr/bin/dask-worker
    pkgsweep_package python-docutils \
        bin:/usr/bin/docutils \
        bin:/usr/bin/rst2html \
        bin:/usr/bin/rst2html4 \
        bin:/usr/bin/rst2html5 \
        bin:/usr/bin/rst2latex \
        bin:/usr/bin/rst2man \
        bin:/usr/bin/rst2odt \
        bin:/usr/bin/rst2pseudoxml \
        bin:/usr/bin/rst2s5 \
        bin:/usr/bin/rst2xetex \
        bin:/usr/bin/rst2xml
    pkgsweep_package python-dunamai \
        bin:/usr/bin/dunamai
    pkgsweep_package python-editorconfig \
        bin:/usr/bin/editorconfig
    pkgsweep_package python-email-validator \
        bin:/usr/bin/email_validator
    pkgsweep_package python-fastapi \
        bin:/usr/bin/fastapi
    pkgsweep_package python-fedora-distro-aliases \
        bin:/usr/bin/resolve-fedora-aliases
    pkgsweep_package python-filetype \
        bin:/usr/bin/filetype
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
