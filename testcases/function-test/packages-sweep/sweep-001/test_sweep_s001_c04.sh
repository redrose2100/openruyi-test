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
# @Desc      :   包完整性扇扫 sweep-001 第 4 例：覆盖 7 个包（gssproxy haveged ibacm iio-sensor-proxy iprutils irqbalance iscsiuio），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 7（bin 14 项，unit 9 项）；时间预算 300~480s，本例预估 340s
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
    pkgsweep_package gssproxy \
        bin:/usr/bin/gssproxy \
        unit:/usr/lib/systemd/system/gssproxy.service
    pkgsweep_package haveged \
        bin:/usr/bin/haveged \
        unit:/usr/lib/systemd/system/haveged.service
    pkgsweep_package ibacm \
        bin:/usr/bin/ib_acme \
        bin:/usr/bin/ibacm \
        unit:/usr/lib/systemd/system/ibacm.service
    pkgsweep_package iio-sensor-proxy \
        bin:/usr/bin/monitor-sensor \
        unit:/usr/lib/systemd/system/iio-sensor-proxy.service
    pkgsweep_package iprutils \
        bin:/usr/bin/iprconfig \
        bin:/usr/bin/iprdbg \
        bin:/usr/bin/iprdump \
        bin:/usr/bin/iprinit \
        bin:/usr/bin/iprsos \
        bin:/usr/bin/iprupdate \
        unit:/usr/lib/systemd/system/iprdump.service \
        unit:/usr/lib/systemd/system/iprinit.service \
        unit:/usr/lib/systemd/system/iprupdate.service
    pkgsweep_package irqbalance \
        bin:/usr/bin/irqbalance \
        unit:/usr/lib/systemd/system/irqbalance.service
    pkgsweep_package iscsiuio \
        bin:/usr/bin/brcm_iscsiuio \
        bin:/usr/bin/iscsiuio \
        unit:/usr/lib/systemd/system/iscsiuio.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
