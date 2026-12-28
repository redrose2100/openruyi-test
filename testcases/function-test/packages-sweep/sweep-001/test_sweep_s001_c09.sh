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
# @Desc      :   包完整性扇扫 sweep-001 第 9 例：覆盖 8 个包（powertop python-rtslib-fb rbd-mirror rdma-ndd resource-agents-ldirectord rtkit samba-ad-dc sddm），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 8（bin 14 项，unit 8 项）；时间预算 300~480s，本例预估 332s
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
    pkgsweep_package powertop \
        bin:/usr/bin/powertop \
        unit:/usr/lib/systemd/system/powertop.service
    pkgsweep_package python-rtslib-fb \
        bin:/usr/bin/targetctl \
        unit:/usr/lib/systemd/system/target.service
    pkgsweep_package rbd-mirror \
        bin:/usr/bin/rbd-mirror \
        unit:/usr/lib/systemd/system/ceph-rbd-mirror@.service
    pkgsweep_package rdma-ndd \
        bin:/usr/bin/rdma-ndd \
        unit:/usr/lib/systemd/system/rdma-ndd.service
    pkgsweep_package resource-agents-ldirectord \
        bin:/usr/bin/ldirectord \
        unit:/usr/lib/systemd/system/ldirectord.service
    pkgsweep_package rtkit \
        bin:/usr/bin/rtkitctl \
        unit:/usr/lib/systemd/system/rtkit-daemon.service
    pkgsweep_package samba-ad-dc \
        bin:/usr/bin/samba \
        bin:/usr/bin/samba_dnsupdate \
        bin:/usr/bin/samba_downgrade_db \
        bin:/usr/bin/samba_kcc \
        bin:/usr/bin/samba_spnupdate \
        bin:/usr/bin/samba_upgradedns \
        unit:/usr/lib/systemd/system/samba.service
    pkgsweep_package sddm \
        bin:/usr/bin/sddm \
        bin:/usr/bin/sddm-greeter-qt6 \
        unit:/usr/lib/systemd/system/sddm.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
