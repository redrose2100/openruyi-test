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
# @Desc      :   包完整性扇扫 sweep-001 第 12 例：覆盖 7 个包（systemd-resolved systemtap-exporter targetcli upower uuidd valkey-compat-redis wtmpdb），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 7（bin 16 项，unit 10 项）；时间预算 300~480s，本例预估 365s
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
    pkgsweep_package systemd-resolved \
        bin:/usr/bin/resolvconf \
        bin:/usr/bin/resolvectl \
        bin:/usr/bin/systemd-resolve \
        unit:/usr/lib/systemd/system/systemd-resolved.service
    pkgsweep_package systemtap-exporter \
        bin:/usr/bin/stap-exporter \
        unit:/usr/lib/systemd/system/stap-exporter.service
    pkgsweep_package targetcli \
        bin:/usr/bin/targetcli \
        bin:/usr/bin/targetclid \
        unit:/usr/lib/systemd/system/targetclid.service
    pkgsweep_package upower \
        bin:/usr/bin/upower \
        unit:/usr/lib/systemd/system/upower.service
    pkgsweep_package uuidd \
        bin:/usr/bin/uuidd \
        unit:/usr/lib/systemd/system/uuidd.service
    pkgsweep_package valkey-compat-redis \
        bin:/usr/bin/redis-benchmark \
        bin:/usr/bin/redis-check-aof \
        bin:/usr/bin/redis-check-rdb \
        bin:/usr/bin/redis-cli \
        bin:/usr/bin/redis-sentinel \
        bin:/usr/bin/redis-server \
        unit:/usr/lib/systemd/system/redis-sentinel.service \
        unit:/usr/lib/systemd/system/redis.service
    pkgsweep_package wtmpdb \
        bin:/usr/bin/last \
        bin:/usr/bin/wtmpdb \
        unit:/usr/lib/systemd/system/wtmpdb-rotate.service \
        unit:/usr/lib/systemd/system/wtmpdb-update-boot.service \
        unit:/usr/lib/systemd/system/wtmpdbd.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
