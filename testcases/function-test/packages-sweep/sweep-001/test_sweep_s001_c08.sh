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
# @Desc      :   包完整性扇扫 sweep-001 第 8 例：覆盖 5 个包（open-isns pacemaker pesign phoronix-test-suite plasma-login-manager），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 5（bin 36 项，unit 9 项）；时间预算 300~480s，本例预估 313s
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
    pkgsweep_package open-isns \
        bin:/usr/bin/isnsadm \
        bin:/usr/bin/isnsd \
        bin:/usr/bin/isnsdd \
        unit:/usr/lib/systemd/system/isnsd.service
    pkgsweep_package pacemaker \
        bin:/usr/bin/attrd_updater \
        bin:/usr/bin/cibadmin \
        bin:/usr/bin/crm_attribute \
        bin:/usr/bin/crm_diff \
        bin:/usr/bin/crm_error \
        bin:/usr/bin/crm_failcount \
        bin:/usr/bin/crm_master \
        bin:/usr/bin/crm_mon \
        bin:/usr/bin/crm_node \
        bin:/usr/bin/crm_report \
        bin:/usr/bin/crm_resource \
        bin:/usr/bin/crm_rule \
        bin:/usr/bin/crm_shadow \
        bin:/usr/bin/crm_simulate \
        bin:/usr/bin/crm_standby \
        bin:/usr/bin/crm_ticket \
        bin:/usr/bin/crm_verify \
        bin:/usr/bin/crmadmin \
        bin:/usr/bin/fence_watchdog \
        bin:/usr/bin/iso8601 \
        bin:/usr/bin/pacemaker-remoted \
        bin:/usr/bin/pacemakerd \
        bin:/usr/bin/stonith_admin \
        unit:/usr/lib/systemd/system/crm_mon.service \
        unit:/usr/lib/systemd/system/pacemaker.service \
        unit:/usr/lib/systemd/system/pacemaker_remote.service
    pkgsweep_package pesign \
        bin:/usr/bin/authvar \
        bin:/usr/bin/efikeygen \
        bin:/usr/bin/pesigcheck \
        bin:/usr/bin/pesign \
        bin:/usr/bin/pesign-client \
        bin:/usr/bin/pesum \
        unit:/usr/lib/systemd/system/pesign.service
    pkgsweep_package phoronix-test-suite \
        bin:/usr/bin/phoronix-test-suite \
        unit:/usr/lib/systemd/system/phoromatic-client.service \
        unit:/usr/lib/systemd/system/phoromatic-server.service \
        unit:/usr/lib/systemd/system/phoronix-result-server.service
    pkgsweep_package plasma-login-manager \
        bin:/usr/bin/plasma-login-wallpaper \
        bin:/usr/bin/plasmalogin \
        bin:/usr/bin/startplasma-login-wayland \
        unit:/usr/lib/systemd/system/plasmalogin.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
