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
# @Desc      :   包完整性扇扫 sweep-001 第 5 例：覆盖 6 个包（iwd iwpmd kubernetes linux-tools lldpad lm_sensors），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 6（bin 36 项，unit 8 项）；时间预算 300~480s，本例预估 320s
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
    pkgsweep_package iwd \
        bin:/usr/bin/hwsim \
        bin:/usr/bin/iwctl \
        bin:/usr/bin/iwmon \
        unit:/usr/lib/systemd/system/ead.service \
        unit:/usr/lib/systemd/system/iwd.service
    pkgsweep_package iwpmd \
        bin:/usr/bin/iwpmd \
        unit:/usr/lib/systemd/system/iwpmd.service
    pkgsweep_package kubernetes \
        bin:/usr/bin/kube-apiserver \
        bin:/usr/bin/kube-controller-manager \
        bin:/usr/bin/kube-proxy \
        bin:/usr/bin/kube-scheduler \
        bin:/usr/bin/kubeadm \
        bin:/usr/bin/kubectl \
        bin:/usr/bin/kubelet \
        unit:/usr/lib/systemd/system/kubelet.service
    pkgsweep_package linux-tools \
        bin:/usr/bin/bootconfig \
        bin:/usr/bin/cpupower \
        bin:/usr/bin/gpio-event-mon \
        bin:/usr/bin/gpio-hammer \
        bin:/usr/bin/gpio-watch \
        bin:/usr/bin/iio_event_monitor \
        bin:/usr/bin/iio_generic_buffer \
        bin:/usr/bin/lsgpio \
        bin:/usr/bin/lsiio \
        bin:/usr/bin/perf \
        bin:/usr/bin/spidev_fdx \
        bin:/usr/bin/spidev_test \
        bin:/usr/bin/tmon \
        bin:/usr/bin/trace \
        bin:/usr/bin/usbip \
        bin:/usr/bin/usbipd \
        unit:/usr/lib/systemd/system/cpupower.service
    pkgsweep_package lldpad \
        bin:/usr/bin/dcbtool \
        bin:/usr/bin/lldpad \
        bin:/usr/bin/lldptool \
        bin:/usr/bin/vdptool \
        unit:/usr/lib/systemd/system/lldpad.service
    pkgsweep_package lm_sensors \
        bin:/usr/bin/fancontrol \
        bin:/usr/bin/pwmconfig \
        bin:/usr/bin/sensors \
        bin:/usr/bin/sensors-conf-convert \
        bin:/usr/bin/sensors-detect \
        unit:/usr/lib/systemd/system/fancontrol.service \
        unit:/usr/lib/systemd/system/lm_sensors.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
