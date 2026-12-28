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
# @Desc      :   包完整性扇扫 sweep-001 第 1 例：覆盖 8 个包（ModemManager acpid autofs autossh bluez-mesh bolt btrbk clamav），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 8（bin 22 项，unit 10 项）；时间预算 300~480s，本例预估 384s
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
    pkgsweep_package ModemManager \
        bin:/usr/bin/ModemManager \
        bin:/usr/bin/mmcli \
        unit:/usr/lib/systemd/system/ModemManager.service
    pkgsweep_package acpid \
        bin:/usr/bin/acpi_listen \
        bin:/usr/bin/acpid \
        bin:/usr/bin/kacpimon \
        unit:/usr/lib/systemd/system/acpid.service
    pkgsweep_package autofs \
        bin:/usr/bin/automount \
        unit:/usr/lib/systemd/system/autofs.service
    pkgsweep_package autossh \
        bin:/usr/bin/autossh \
        unit:/usr/lib/systemd/system/autossh@.service
    pkgsweep_package bluez-mesh \
        bin:/usr/bin/mesh-cfgclient \
        bin:/usr/bin/mesh-cfgtest \
        unit:/usr/lib/systemd/system/bluetooth-mesh.service
    pkgsweep_package bolt \
        bin:/usr/bin/boltctl \
        unit:/usr/lib/systemd/system/bolt.service
    pkgsweep_package btrbk \
        bin:/usr/bin/btrbk \
        bin:/usr/bin/lsbtr \
        unit:/usr/lib/systemd/system/btrbk.service
    pkgsweep_package clamav \
        bin:/usr/bin/clambc \
        bin:/usr/bin/clamconf \
        bin:/usr/bin/clamd \
        bin:/usr/bin/clamdscan \
        bin:/usr/bin/clamdtop \
        bin:/usr/bin/clamonacc \
        bin:/usr/bin/clamscan \
        bin:/usr/bin/clamsubmit \
        bin:/usr/bin/freshclam \
        bin:/usr/bin/sigtool \
        unit:/usr/lib/systemd/system/clamd.service \
        unit:/usr/lib/systemd/system/clamonacc.service \
        unit:/usr/lib/systemd/system/freshclam.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
