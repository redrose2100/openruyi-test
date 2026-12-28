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
# @Desc      :   包完整性扇扫 sweep-002 第 19 例：覆盖 19 个包（patchelf pbzip2 perl-Archive-Tar perl-Archive-Zip perl-Date-Manip perl-Devel-CheckLib perl-Digest-SHA perl-Env-Path perl-File-Find-Object-Rule perl-File-Find-Rule perl-GD perl-Games-Solitaire-Verify perl-HTML-Tree perl-IO-Compress-Brotli perl-JSON-PP perl-Log-Log4perl perl-Module-Build perl-Module-CoreList perl-Module-ScanDeps），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 19（bin 25 项，unit 0 项）；时间预算 300~480s，本例预估 309s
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
    pkgsweep_package patchelf \
        bin:/usr/bin/patchelf
    pkgsweep_package pbzip2 \
        bin:/usr/bin/pbunzip2 \
        bin:/usr/bin/pbzcat \
        bin:/usr/bin/pbzip2
    pkgsweep_package perl-Archive-Tar \
        bin:/usr/bin/ptar \
        bin:/usr/bin/ptardiff \
        bin:/usr/bin/ptargrep
    pkgsweep_package perl-Archive-Zip \
        bin:/usr/bin/crc32
    pkgsweep_package perl-Date-Manip \
        bin:/usr/bin/dm_date \
        bin:/usr/bin/dm_zdump
    pkgsweep_package perl-Devel-CheckLib \
        bin:/usr/bin/use-devel-checklib
    pkgsweep_package perl-Digest-SHA \
        bin:/usr/bin/shasum
    pkgsweep_package perl-Env-Path \
        bin:/usr/bin/envpath
    pkgsweep_package perl-File-Find-Object-Rule \
        bin:/usr/bin/findorule
    pkgsweep_package perl-File-Find-Rule \
        bin:/usr/bin/findrule
    pkgsweep_package perl-GD \
        bin:/usr/bin/bdf2gdfont.pl
    pkgsweep_package perl-Games-Solitaire-Verify \
        bin:/usr/bin/expand-solitaire-multi-card-moves \
        bin:/usr/bin/verify-solitaire-solution
    pkgsweep_package perl-HTML-Tree \
        bin:/usr/bin/htmltree
    pkgsweep_package perl-IO-Compress-Brotli \
        bin:/usr/bin/bro-perl
    pkgsweep_package perl-JSON-PP \
        bin:/usr/bin/json_pp
    pkgsweep_package perl-Log-Log4perl \
        bin:/usr/bin/l4p-tmpl
    pkgsweep_package perl-Module-Build \
        bin:/usr/bin/config_data
    pkgsweep_package perl-Module-CoreList \
        bin:/usr/bin/corelist
    pkgsweep_package perl-Module-ScanDeps \
        bin:/usr/bin/scandeps.pl
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
