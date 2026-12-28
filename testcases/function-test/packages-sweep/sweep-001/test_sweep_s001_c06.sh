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
# @Desc      :   包完整性扇扫 sweep-001 第 6 例：覆盖 3 个包（lm_sensors-sensord moby nfs-client），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 3（bin 23 项，unit 12 项）；时间预算 300~480s，本例预估 356s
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
    pkgsweep_package lm_sensors-sensord \
        bin:/usr/bin/sensord \
        unit:/usr/lib/systemd/system/sensord.service
    pkgsweep_package moby \
        bin:/usr/bin/docker-proxy \
        bin:/usr/bin/dockerd \
        unit:/usr/lib/systemd/system/docker.service
    pkgsweep_package nfs-client \
        bin:/usr/bin/blkmapd \
        bin:/usr/bin/mount.nfs \
        bin:/usr/bin/mount.nfs4 \
        bin:/usr/bin/mountstats \
        bin:/usr/bin/nfsconf \
        bin:/usr/bin/nfsdcld \
        bin:/usr/bin/nfsidmap \
        bin:/usr/bin/nfsiostat \
        bin:/usr/bin/nfsstat \
        bin:/usr/bin/rpc.gssd \
        bin:/usr/bin/rpc.idmapd \
        bin:/usr/bin/rpc.statd \
        bin:/usr/bin/rpc.svcgssd \
        bin:/usr/bin/rpcctl \
        bin:/usr/bin/rpcdebug \
        bin:/usr/bin/showmount \
        bin:/usr/bin/sm-notify \
        bin:/usr/bin/start-statd \
        bin:/usr/bin/umount.nfs \
        bin:/usr/bin/umount.nfs4 \
        unit:/usr/lib/systemd/system/auth-rpcgss-module.service \
        unit:/usr/lib/systemd/system/fsidd.service \
        unit:/usr/lib/systemd/system/nfs-blkmap.service \
        unit:/usr/lib/systemd/system/nfs-idmapd.service \
        unit:/usr/lib/systemd/system/nfs-utils.service \
        unit:/usr/lib/systemd/system/nfsdcld.service \
        unit:/usr/lib/systemd/system/rpc-gssd.service \
        unit:/usr/lib/systemd/system/rpc-statd-notify.service \
        unit:/usr/lib/systemd/system/rpc-statd.service \
        unit:/usr/lib/systemd/system/rpc-svcgssd.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
