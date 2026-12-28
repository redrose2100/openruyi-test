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
# @Desc      :   包完整性扇扫 sweep-001 第 11 例：覆盖 5 个包（system-config-printer systemd-boot systemd-container systemd-homed systemd-networkd），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 5（bin 13 项，unit 12 项）；时间预算 300~480s，本例预估 383s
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
    pkgsweep_package system-config-printer \
        bin:/usr/bin/install-printerdriver \
        bin:/usr/bin/scp-dbus-service \
        bin:/usr/bin/system-config-printer \
        bin:/usr/bin/system-config-printer-applet \
        unit:/usr/lib/systemd/system/configure-printer@.service
    pkgsweep_package systemd-boot \
        bin:/usr/bin/bootctl \
        unit:/usr/lib/systemd/system/systemd-boot-update.service \
        unit:/usr/lib/systemd/system/systemd-bootctl@.service
    pkgsweep_package systemd-container \
        bin:/usr/bin/importctl \
        bin:/usr/bin/machinectl \
        bin:/usr/bin/portablectl \
        bin:/usr/bin/systemd-nspawn \
        bin:/usr/bin/systemd-vmspawn \
        unit:/usr/lib/systemd/system/systemd-machined.service \
        unit:/usr/lib/systemd/system/systemd-nspawn@.service \
        unit:/usr/lib/systemd/system/systemd-portabled.service
    pkgsweep_package systemd-homed \
        bin:/usr/bin/homectl \
        bin:/usr/bin/systemd-home-fallback-shell \
        unit:/usr/lib/systemd/system/systemd-homed-activate.service \
        unit:/usr/lib/systemd/system/systemd-homed-firstboot.service \
        unit:/usr/lib/systemd/system/systemd-homed.service
    pkgsweep_package systemd-networkd \
        bin:/usr/bin/networkctl \
        unit:/usr/lib/systemd/system/systemd-network-generator.service \
        unit:/usr/lib/systemd/system/systemd-networkd-wait-online.service \
        unit:/usr/lib/systemd/system/systemd-networkd.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
