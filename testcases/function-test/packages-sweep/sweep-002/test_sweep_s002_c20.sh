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
# @Desc      :   包完整性扇扫 sweep-002 第 20 例：覆盖 19 个包（perl-Module-Util perl-Package-Stash perl-Parse-Yapp perl-Perl-Critic perl-Perl-MinimumVersion perl-Perl-Tidy perl-Pod-Checker perl-Pod-Coverage perl-Pod-Markdown perl-Pod-Parser perl-Pod-Perldoc perl-Pod-Spell perl-Pod-Usage perl-SGMLSpm perl-Spreadsheet-WriteExcel perl-String-ShellQuote perl-Template-Toolkit perl-Text-BibTeX perl-WWW-Mechanize），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 19（bin 23 项，unit 0 项）；时间预算 300~480s，本例预估 309s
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
    pkgsweep_package perl-Module-Util \
        bin:/usr/bin/pm_which
    pkgsweep_package perl-Package-Stash \
        bin:/usr/bin/package-stash-conflicts
    pkgsweep_package perl-Parse-Yapp \
        bin:/usr/bin/yapp
    pkgsweep_package perl-Perl-Critic \
        bin:/usr/bin/perlcritic
    pkgsweep_package perl-Perl-MinimumVersion \
        bin:/usr/bin/perlver
    pkgsweep_package perl-Perl-Tidy \
        bin:/usr/bin/perltidy
    pkgsweep_package perl-Pod-Checker \
        bin:/usr/bin/podchecker
    pkgsweep_package perl-Pod-Coverage \
        bin:/usr/bin/pod_cover
    pkgsweep_package perl-Pod-Markdown \
        bin:/usr/bin/pod2markdown
    pkgsweep_package perl-Pod-Parser \
        bin:/usr/bin/podselect
    pkgsweep_package perl-Pod-Perldoc \
        bin:/usr/bin/perldoc
    pkgsweep_package perl-Pod-Spell \
        bin:/usr/bin/podspell
    pkgsweep_package perl-Pod-Usage \
        bin:/usr/bin/pod2usage
    pkgsweep_package perl-SGMLSpm \
        bin:/usr/bin/sgmlspl \
        bin:/usr/bin/sgmlspl.pl
    pkgsweep_package perl-Spreadsheet-WriteExcel \
        bin:/usr/bin/chartex
    pkgsweep_package perl-String-ShellQuote \
        bin:/usr/bin/shell-quote
    pkgsweep_package perl-Template-Toolkit \
        bin:/usr/bin/tpage \
        bin:/usr/bin/ttree
    pkgsweep_package perl-Text-BibTeX \
        bin:/usr/bin/biblex \
        bin:/usr/bin/bibparse \
        bin:/usr/bin/dumpnames
    pkgsweep_package perl-WWW-Mechanize \
        bin:/usr/bin/mech-dump
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
