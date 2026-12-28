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
# @Desc      :   包完整性扇扫 sweep-001 第 2 例：覆盖 4 个包（clevis cloud-init colord conntrack-tools），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 4（bin 30 项，unit 10 项）；时间预算 300~480s，本例预估 320s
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
    pkgsweep_package clevis \
        bin:/usr/bin/clevis \
        bin:/usr/bin/clevis-decrypt \
        bin:/usr/bin/clevis-decrypt-file \
        bin:/usr/bin/clevis-decrypt-null \
        bin:/usr/bin/clevis-decrypt-sss \
        bin:/usr/bin/clevis-decrypt-tang \
        bin:/usr/bin/clevis-encrypt-file \
        bin:/usr/bin/clevis-encrypt-null \
        bin:/usr/bin/clevis-encrypt-sss \
        bin:/usr/bin/clevis-encrypt-tang \
        bin:/usr/bin/clevis-luks-bind \
        bin:/usr/bin/clevis-luks-common-functions \
        bin:/usr/bin/clevis-luks-edit \
        bin:/usr/bin/clevis-luks-list \
        bin:/usr/bin/clevis-luks-pass \
        bin:/usr/bin/clevis-luks-regen \
        bin:/usr/bin/clevis-luks-report \
        bin:/usr/bin/clevis-luks-unbind \
        bin:/usr/bin/clevis-luks-unlock \
        unit:/usr/lib/systemd/system/clevis-luks-askpass.service \
        unit:/usr/lib/systemd/system/clevis-luks-pkcs11-askpass.service
    pkgsweep_package cloud-init \
        bin:/usr/bin/cloud-id \
        bin:/usr/bin/cloud-init \
        bin:/usr/bin/cloud-init-per \
        unit:/usr/lib/systemd/system/cloud-config.service \
        unit:/usr/lib/systemd/system/cloud-final.service \
        unit:/usr/lib/systemd/system/cloud-init-hotplugd.service \
        unit:/usr/lib/systemd/system/cloud-init-local.service \
        unit:/usr/lib/systemd/system/cloud-init-main.service \
        unit:/usr/lib/systemd/system/cloud-init-network.service
    pkgsweep_package colord \
        bin:/usr/bin/cd-create-profile \
        bin:/usr/bin/cd-fix-profile \
        bin:/usr/bin/cd-iccdump \
        bin:/usr/bin/cd-it8 \
        bin:/usr/bin/colormgr \
        unit:/usr/lib/systemd/system/colord.service
    pkgsweep_package conntrack-tools \
        bin:/usr/bin/conntrack \
        bin:/usr/bin/conntrackd \
        bin:/usr/bin/nfct \
        unit:/usr/lib/systemd/system/conntrackd.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
