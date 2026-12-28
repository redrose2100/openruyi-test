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
# @Desc      :   包完整性扇扫 sweep-003 第 18 例：覆盖 18 个包（man-pages mesa-vulkan-layers meson osc ostra-cg po4a psutils pyside6-tools python-alembic python-ansible-core python-antlr4-python3-runtime python-argcomplete python-argparse-manpage python-binaryornot python-bottle python-build python-cart python-cfgrib），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 69 项，unit 0 项）；时间预算 300~480s，本例预估 304s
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
    pkgsweep_package man-pages \
        bin:/usr/bin/diffman-git \
        bin:/usr/bin/grepc \
        bin:/usr/bin/grepc_c \
        bin:/usr/bin/grepc_mk \
        bin:/usr/bin/mansect \
        bin:/usr/bin/mansectf \
        bin:/usr/bin/pdfman \
        bin:/usr/bin/sortman
    pkgsweep_package mesa-vulkan-layers \
        bin:/usr/bin/mesa-overlay-control.py \
        bin:/usr/bin/mesa-screenshot-control.py
    pkgsweep_package meson \
        bin:/usr/bin/meson
    pkgsweep_package osc \
        bin:/usr/bin/git-obs \
        bin:/usr/bin/git-osc-precommit-hook \
        bin:/usr/bin/osc
    pkgsweep_package ostra-cg \
        bin:/usr/bin/ostra-cg
    pkgsweep_package po4a \
        bin:/usr/bin/msguntypot \
        bin:/usr/bin/po4a \
        bin:/usr/bin/po4a-display-man \
        bin:/usr/bin/po4a-display-pod \
        bin:/usr/bin/po4a-gettextize \
        bin:/usr/bin/po4a-normalize \
        bin:/usr/bin/po4a-translate \
        bin:/usr/bin/po4a-updatepo
    pkgsweep_package psutils \
        bin:/usr/bin/epsffit \
        bin:/usr/bin/extractres \
        bin:/usr/bin/includeres \
        bin:/usr/bin/psbook \
        bin:/usr/bin/psjoin \
        bin:/usr/bin/psnup \
        bin:/usr/bin/psresize \
        bin:/usr/bin/psselect \
        bin:/usr/bin/pstops
    pkgsweep_package pyside6-tools \
        bin:/usr/bin/pyside6-android-deploy \
        bin:/usr/bin/pyside6-balsam \
        bin:/usr/bin/pyside6-balsamui \
        bin:/usr/bin/pyside6-deploy \
        bin:/usr/bin/pyside6-designer \
        bin:/usr/bin/pyside6-genpyi \
        bin:/usr/bin/pyside6-metaobjectdump \
        bin:/usr/bin/pyside6-project \
        bin:/usr/bin/pyside6-qml \
        bin:/usr/bin/pyside6-qmlformat \
        bin:/usr/bin/pyside6-qmllint \
        bin:/usr/bin/pyside6-qmlls \
        bin:/usr/bin/pyside6-qsb \
        bin:/usr/bin/pyside6-qtpy2cpp \
        bin:/usr/bin/pyside6-svgtoqml
    pkgsweep_package python-alembic \
        bin:/usr/bin/alembic
    pkgsweep_package python-ansible-core \
        bin:/usr/bin/ansible \
        bin:/usr/bin/ansible-config \
        bin:/usr/bin/ansible-console \
        bin:/usr/bin/ansible-doc \
        bin:/usr/bin/ansible-galaxy \
        bin:/usr/bin/ansible-inventory \
        bin:/usr/bin/ansible-playbook \
        bin:/usr/bin/ansible-pull \
        bin:/usr/bin/ansible-test \
        bin:/usr/bin/ansible-vault
    pkgsweep_package python-antlr4-python3-runtime \
        bin:/usr/bin/pygrun
    pkgsweep_package python-argcomplete \
        bin:/usr/bin/activate-global-python-argcomplete \
        bin:/usr/bin/python-argcomplete-check-easy-install-script \
        bin:/usr/bin/register-python-argcomplete
    pkgsweep_package python-argparse-manpage \
        bin:/usr/bin/argparse-manpage
    pkgsweep_package python-binaryornot \
        bin:/usr/bin/binaryornot
    pkgsweep_package python-bottle \
        bin:/usr/bin/bottle \
        bin:/usr/bin/bottle.py
    pkgsweep_package python-build \
        bin:/usr/bin/pyproject-build
    pkgsweep_package python-cart \
        bin:/usr/bin/cart
    pkgsweep_package python-cfgrib \
        bin:/usr/bin/cfgrib
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
