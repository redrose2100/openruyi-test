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
# @Desc      :   包完整性扇扫 sweep-001 第 10 例：覆盖 6 个包（seatd speech-dispatcher srp_daemon sysrepo-notifd sysrepo-plugind sysstat），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 6（bin 18 项，unit 10 项）；时间预算 300~480s，本例预估 350s
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages-sweep/lib/pkgsweep.sh"

EXECUTE_T=600
# 本例是否含 systemd unit 检查：为 1 时 pkgsweep_init 先证 systemd 总线可用，
# 不可用就整例 exit 255（skip），避免把「容器里没有 systemd」记成「服务起不来」。
SWEEP_HAS_UNITS=1

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgsweep_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    pkgsweep_package seatd \
        bin:/usr/bin/seatd \
        bin:/usr/bin/seatd-launch \
        unit:/usr/lib/systemd/system/seatd.service
    pkgsweep_package speech-dispatcher \
        bin:/usr/bin/spd-conf \
        bin:/usr/bin/spd-say \
        bin:/usr/bin/spdsend \
        bin:/usr/bin/speech-dispatcher \
        unit:/usr/lib/systemd/system/speech-dispatcherd.service
    pkgsweep_package srp_daemon \
        bin:/usr/bin/ibsrpdm \
        bin:/usr/bin/run_srp_daemon \
        bin:/usr/bin/srp_daemon \
        unit:/usr/lib/systemd/system/srp_daemon.service \
        unit:/usr/lib/systemd/system/srp_daemon_port@.service
    pkgsweep_package sysrepo-notifd \
        bin:/usr/bin/sysrepo-notifd \
        unit:/usr/lib/systemd/system/sysrepo-notifd.service
    pkgsweep_package sysrepo-plugind \
        bin:/usr/bin/sysrepo-plugind \
        unit:/usr/lib/systemd/system/sysrepo-plugind.service
    pkgsweep_package sysstat \
        bin:/usr/bin/cifsiostat \
        bin:/usr/bin/iostat \
        bin:/usr/bin/mpstat \
        bin:/usr/bin/pidstat \
        bin:/usr/bin/sadf \
        bin:/usr/bin/sar \
        bin:/usr/bin/tapestat \
        unit:/usr/lib/systemd/system/sysstat-collect.service \
        unit:/usr/lib/systemd/system/sysstat-rotate.service \
        unit:/usr/lib/systemd/system/sysstat-summary.service \
        unit:/usr/lib/systemd/system/sysstat.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
