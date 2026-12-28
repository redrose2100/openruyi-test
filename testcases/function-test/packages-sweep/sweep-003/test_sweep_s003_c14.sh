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
# @Desc      :   包完整性扇扫 sweep-003 第 14 例：覆盖 18 个包（wireplumber wl-clipboard wlogout woff2 wofi wolfssl xapian xauth xcursorgen xdg-user-dirs xdg-utils xdpyinfo xerces-c xevd xeve xmlstarlet xmlto xmltoman），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 62 项，unit 0 项）；时间预算 300~480s，本例预估 301s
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
    pkgsweep_package wireplumber \
        bin:/usr/bin/wireplumber \
        bin:/usr/bin/wpctl \
        bin:/usr/bin/wpexec
    pkgsweep_package wl-clipboard \
        bin:/usr/bin/wl-copy \
        bin:/usr/bin/wl-paste
    pkgsweep_package wlogout \
        bin:/usr/bin/wlogout
    pkgsweep_package woff2 \
        bin:/usr/bin/woff2_compress \
        bin:/usr/bin/woff2_decompress \
        bin:/usr/bin/woff2_info
    pkgsweep_package wofi \
        bin:/usr/bin/wofi
    pkgsweep_package wolfssl \
        bin:/usr/bin/wolfssl-config
    pkgsweep_package xapian \
        bin:/usr/bin/copydatabase \
        bin:/usr/bin/quest \
        bin:/usr/bin/simpleexpand \
        bin:/usr/bin/simpleindex \
        bin:/usr/bin/simplesearch \
        bin:/usr/bin/xapian-check \
        bin:/usr/bin/xapian-compact \
        bin:/usr/bin/xapian-config \
        bin:/usr/bin/xapian-delve \
        bin:/usr/bin/xapian-metadata \
        bin:/usr/bin/xapian-pos \
        bin:/usr/bin/xapian-progsrv \
        bin:/usr/bin/xapian-replicate \
        bin:/usr/bin/xapian-replicate-server \
        bin:/usr/bin/xapian-tcpsrv
    pkgsweep_package xauth \
        bin:/usr/bin/xauth
    pkgsweep_package xcursorgen \
        bin:/usr/bin/xcursorgen
    pkgsweep_package xdg-user-dirs \
        bin:/usr/bin/xdg-user-dir \
        bin:/usr/bin/xdg-user-dirs-update
    pkgsweep_package xdg-utils \
        bin:/usr/bin/xdg-desktop-icon \
        bin:/usr/bin/xdg-desktop-menu \
        bin:/usr/bin/xdg-email \
        bin:/usr/bin/xdg-icon-resource \
        bin:/usr/bin/xdg-mime \
        bin:/usr/bin/xdg-open \
        bin:/usr/bin/xdg-screensaver \
        bin:/usr/bin/xdg-settings
    pkgsweep_package xdpyinfo \
        bin:/usr/bin/xdpyinfo
    pkgsweep_package xerces-c \
        bin:/usr/bin/CreateDOMDocument \
        bin:/usr/bin/DOMCount \
        bin:/usr/bin/DOMPrint \
        bin:/usr/bin/EnumVal \
        bin:/usr/bin/MemParse \
        bin:/usr/bin/PParse \
        bin:/usr/bin/PSVIWriter \
        bin:/usr/bin/Redirect \
        bin:/usr/bin/SAX2Count \
        bin:/usr/bin/SAX2Print \
        bin:/usr/bin/SAXCount \
        bin:/usr/bin/SAXPrint \
        bin:/usr/bin/SCMPrint \
        bin:/usr/bin/SEnumVal \
        bin:/usr/bin/StdInParse \
        bin:/usr/bin/XInclude
    pkgsweep_package xevd \
        bin:/usr/bin/xevdb_app
    pkgsweep_package xeve \
        bin:/usr/bin/xeveb_app
    pkgsweep_package xmlstarlet \
        bin:/usr/bin/xmlstarlet
    pkgsweep_package xmlto \
        bin:/usr/bin/xmlif \
        bin:/usr/bin/xmlto
    pkgsweep_package xmltoman \
        bin:/usr/bin/xmlmantohtml \
        bin:/usr/bin/xmltoman
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
