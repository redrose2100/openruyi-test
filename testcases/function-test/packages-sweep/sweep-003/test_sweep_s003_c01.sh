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
# @Desc      :   包完整性扇扫 sweep-003 第 1 例：覆盖 19 个包（perl-XML-XPath perl-YAML-PP phonon picoclaw picocom pigz pinentry-emacs pinentry-tty pinfo pixz pkgconf pkgconf-pkg-config plasma-desktop-emojier plasma-sdk plasma-systemmonitor plzip pmix pngquant policycoreutils），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 19（bin 56 项，unit 0 项）；时间预算 300~480s，本例预估 319s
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
    pkgsweep_package perl-XML-XPath \
        bin:/usr/bin/xpath
    pkgsweep_package perl-YAML-PP \
        bin:/usr/bin/yamlpp-events \
        bin:/usr/bin/yamlpp-highlight \
        bin:/usr/bin/yamlpp-load \
        bin:/usr/bin/yamlpp-load-dump \
        bin:/usr/bin/yamlpp-parse-emit
    pkgsweep_package phonon \
        bin:/usr/bin/phononsettings
    pkgsweep_package picoclaw \
        bin:/usr/bin/picoclaw \
        bin:/usr/bin/picoclaw-launcher \
        bin:/usr/bin/picoclaw-launcher-tui
    pkgsweep_package picocom \
        bin:/usr/bin/picocom
    pkgsweep_package pigz \
        bin:/usr/bin/pigz \
        bin:/usr/bin/unpigz
    pkgsweep_package pinentry-emacs \
        bin:/usr/bin/pinentry-emacs
    pkgsweep_package pinentry-tty \
        bin:/usr/bin/pinentry-tty
    pkgsweep_package pinfo \
        bin:/usr/bin/pinfo
    pkgsweep_package pixz \
        bin:/usr/bin/pixz
    pkgsweep_package pkgconf \
        bin:/usr/bin/bomtool \
        bin:/usr/bin/pccritic \
        bin:/usr/bin/pkgconf \
        bin:/usr/bin/spdxtool
    pkgsweep_package pkgconf-pkg-config \
        bin:/usr/bin/pkg-config \
        bin:/usr/bin/riscv64-openruyi-linux-gnu-pkg-config
    pkgsweep_package plasma-desktop-emojier \
        bin:/usr/bin/plasma-emojier
    pkgsweep_package plasma-sdk \
        bin:/usr/bin/iconexplorer \
        bin:/usr/bin/kqml \
        bin:/usr/bin/lookandfeelexplorer \
        bin:/usr/bin/plasmaengineexplorer \
        bin:/usr/bin/plasmathemeexplorer \
        bin:/usr/bin/plasmoidviewer
    pkgsweep_package plasma-systemmonitor \
        bin:/usr/bin/plasma-systemmonitor
    pkgsweep_package plzip \
        bin:/usr/bin/plzip
    pkgsweep_package pmix \
        bin:/usr/bin/palloc \
        bin:/usr/bin/pattrs \
        bin:/usr/bin/pctrl \
        bin:/usr/bin/pevent \
        bin:/usr/bin/plookup \
        bin:/usr/bin/pmix_info \
        bin:/usr/bin/pps \
        bin:/usr/bin/pquery
    pkgsweep_package pngquant \
        bin:/usr/bin/pngquant
    pkgsweep_package policycoreutils \
        bin:/usr/bin/fixfiles \
        bin:/usr/bin/genhomedircon \
        bin:/usr/bin/load_policy \
        bin:/usr/bin/restorecon \
        bin:/usr/bin/restorecon_xattr \
        bin:/usr/bin/secon \
        bin:/usr/bin/semodule \
        bin:/usr/bin/semodule_expand \
        bin:/usr/bin/semodule_link \
        bin:/usr/bin/semodule_package \
        bin:/usr/bin/semodule_unpackage \
        bin:/usr/bin/sestatus \
        bin:/usr/bin/setfiles \
        bin:/usr/bin/setsebool \
        bin:/usr/bin/unsetfiles
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
