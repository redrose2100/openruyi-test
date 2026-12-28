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
# @Desc      :   包完整性扇扫 sweep-002 第 10 例：覆盖 18 个包（libburn libbytesize libcaca libcanberra-gtk3 libcap-ng-utils libcap-progs libcdio libcdio-paranoia libcdr libcgroup-tools libcmis libcroco libdeflate libdwarf-tools libe-book libeconf-utils libeot libetonyek），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 66 项，unit 0 项）；时间预算 300~480s，本例预估 302s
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
    pkgsweep_package libburn \
        bin:/usr/bin/cdrecord \
        bin:/usr/bin/cdrskin
    pkgsweep_package libbytesize \
        bin:/usr/bin/bscalc
    pkgsweep_package libcaca \
        bin:/usr/bin/cacaclock \
        bin:/usr/bin/cacademo \
        bin:/usr/bin/cacafire \
        bin:/usr/bin/cacaplay \
        bin:/usr/bin/cacaserver \
        bin:/usr/bin/cacaview \
        bin:/usr/bin/img2txt
    pkgsweep_package libcanberra-gtk3 \
        bin:/usr/bin/canberra-gtk-play
    pkgsweep_package libcap-ng-utils \
        bin:/usr/bin/captest \
        bin:/usr/bin/filecap \
        bin:/usr/bin/netcap \
        bin:/usr/bin/pscap
    pkgsweep_package libcap-progs \
        bin:/usr/bin/capsh \
        bin:/usr/bin/getcap \
        bin:/usr/bin/getpcaps \
        bin:/usr/bin/setcap
    pkgsweep_package libcdio \
        bin:/usr/bin/cd-drive \
        bin:/usr/bin/cd-info \
        bin:/usr/bin/cd-read \
        bin:/usr/bin/cdda-player \
        bin:/usr/bin/iso-info \
        bin:/usr/bin/iso-read \
        bin:/usr/bin/mmc-tool
    pkgsweep_package libcdio-paranoia \
        bin:/usr/bin/cd-paranoia
    pkgsweep_package libcdr \
        bin:/usr/bin/cdr2raw \
        bin:/usr/bin/cdr2text \
        bin:/usr/bin/cdr2xhtml \
        bin:/usr/bin/cmx2raw \
        bin:/usr/bin/cmx2text \
        bin:/usr/bin/cmx2xhtml
    pkgsweep_package libcgroup-tools \
        bin:/usr/bin/cgclassify \
        bin:/usr/bin/cgconfigparser \
        bin:/usr/bin/cgcreate \
        bin:/usr/bin/cgdelete \
        bin:/usr/bin/cgexec \
        bin:/usr/bin/cgget \
        bin:/usr/bin/cgset \
        bin:/usr/bin/cgsnapshot \
        bin:/usr/bin/cgxget \
        bin:/usr/bin/cgxset \
        bin:/usr/bin/libcgroup_systemd_idle_thread \
        bin:/usr/bin/lscgroup \
        bin:/usr/bin/lssubsys
    pkgsweep_package libcmis \
        bin:/usr/bin/cmis-client
    pkgsweep_package libcroco \
        bin:/usr/bin/csslint-0.6
    pkgsweep_package libdeflate \
        bin:/usr/bin/libdeflate-gunzip \
        bin:/usr/bin/libdeflate-gzip
    pkgsweep_package libdwarf-tools \
        bin:/usr/bin/dwarfdump \
        bin:/usr/bin/dwarfgen
    pkgsweep_package libe-book \
        bin:/usr/bin/ebook2html \
        bin:/usr/bin/ebook2raw \
        bin:/usr/bin/ebook2text
    pkgsweep_package libeconf-utils \
        bin:/usr/bin/econftool
    pkgsweep_package libeot \
        bin:/usr/bin/eot2ttf
    pkgsweep_package libetonyek \
        bin:/usr/bin/key2raw \
        bin:/usr/bin/key2text \
        bin:/usr/bin/key2xhtml \
        bin:/usr/bin/numbers2csv \
        bin:/usr/bin/numbers2raw \
        bin:/usr/bin/numbers2text \
        bin:/usr/bin/pages2html \
        bin:/usr/bin/pages2raw \
        bin:/usr/bin/pages2text
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
