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
# @Desc      :   包完整性扇扫 sweep-001 第 7 例：覆盖 6 个包（nfs-kernel-server node-exporter nscd numad ollama open-iscsi），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 6（bin 21 项，unit 9 项）；时间预算 300~480s，本例预估 337s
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
    pkgsweep_package nfs-kernel-server \
        bin:/usr/bin/exportfs \
        bin:/usr/bin/fsidd \
        bin:/usr/bin/nfsdclddb \
        bin:/usr/bin/nfsdclnts \
        bin:/usr/bin/nfsdcltrack \
        bin:/usr/bin/nfsdctl \
        bin:/usr/bin/nfsref \
        bin:/usr/bin/rpc.mountd \
        bin:/usr/bin/rpc.nfsd \
        unit:/usr/lib/systemd/system/nfs-mountd.service \
        unit:/usr/lib/systemd/system/nfs-server.service
    pkgsweep_package node-exporter \
        bin:/usr/bin/node_exporter \
        unit:/usr/lib/systemd/system/node-exporter.service
    pkgsweep_package nscd \
        bin:/usr/bin/nscd \
        unit:/usr/lib/systemd/system/nscd.service
    pkgsweep_package numad \
        bin:/usr/bin/numad \
        unit:/usr/lib/systemd/system/numad.service
    pkgsweep_package ollama \
        bin:/usr/bin/ollama \
        unit:/usr/lib/systemd/system/ollama.service
    pkgsweep_package open-iscsi \
        bin:/usr/bin/iscsi-gen-initiatorname \
        bin:/usr/bin/iscsi-iname \
        bin:/usr/bin/iscsi_discovery \
        bin:/usr/bin/iscsi_fw_login \
        bin:/usr/bin/iscsi_offload \
        bin:/usr/bin/iscsiadm \
        bin:/usr/bin/iscsid \
        bin:/usr/bin/iscsistart \
        unit:/usr/lib/systemd/system/iscsi-init.service \
        unit:/usr/lib/systemd/system/iscsi.service \
        unit:/usr/lib/systemd/system/iscsid.service
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
