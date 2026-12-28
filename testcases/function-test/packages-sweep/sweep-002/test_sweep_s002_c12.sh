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
# @Desc      :   包完整性扇扫 sweep-002 第 12 例：覆盖 18 个包（libnfs libnl-cli libnotify libnumbertext libosinfo libotf libpagemaker libpaper libqaccessibilityclient libqb-doxygen2man libqmi libqxp libraw librsvg libsepol-utils libstaroffice libstoragemgmt-plugins libtar），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 103 项，unit 0 项）；时间预算 300~480s，本例预估 310s
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages-sweep/lib/pkgsweep.sh"

EXECUTE_T=600
# 本例是否含 systemd unit 检查：为 1 时 pkgsweep_init 先证 systemd 总线可用，
# 不可用就整例 exit 255（skip），避免把「容器里没有 systemd」记成「服务起不来」。
SWEEP_HAS_UNITS=0

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgsweep_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    pkgsweep_package libnfs \
        bin:/usr/bin/nfs-cat \
        bin:/usr/bin/nfs-cp \
        bin:/usr/bin/nfs-ls \
        bin:/usr/bin/nfs-stat
    pkgsweep_package libnl-cli \
        bin:/usr/bin/genl-ctrl-list \
        bin:/usr/bin/idiag-socket-details \
        bin:/usr/bin/nf-ct-add \
        bin:/usr/bin/nf-ct-events \
        bin:/usr/bin/nf-ct-list \
        bin:/usr/bin/nf-exp-add \
        bin:/usr/bin/nf-exp-delete \
        bin:/usr/bin/nf-exp-list \
        bin:/usr/bin/nf-log \
        bin:/usr/bin/nf-monitor \
        bin:/usr/bin/nf-queue \
        bin:/usr/bin/nl-addr-add \
        bin:/usr/bin/nl-addr-delete \
        bin:/usr/bin/nl-addr-list \
        bin:/usr/bin/nl-class-add \
        bin:/usr/bin/nl-class-delete \
        bin:/usr/bin/nl-class-list \
        bin:/usr/bin/nl-classid-lookup \
        bin:/usr/bin/nl-cls-add \
        bin:/usr/bin/nl-cls-delete \
        bin:/usr/bin/nl-cls-list \
        bin:/usr/bin/nl-fib-lookup \
        bin:/usr/bin/nl-link-enslave \
        bin:/usr/bin/nl-link-ifindex2name \
        bin:/usr/bin/nl-link-list \
        bin:/usr/bin/nl-link-name2ifindex \
        bin:/usr/bin/nl-link-release \
        bin:/usr/bin/nl-link-set \
        bin:/usr/bin/nl-link-stats \
        bin:/usr/bin/nl-list-caches \
        bin:/usr/bin/nl-list-sockets \
        bin:/usr/bin/nl-monitor \
        bin:/usr/bin/nl-neigh-add \
        bin:/usr/bin/nl-neigh-delete \
        bin:/usr/bin/nl-neigh-list \
        bin:/usr/bin/nl-neightbl-list \
        bin:/usr/bin/nl-nh-list \
        bin:/usr/bin/nl-pktloc-lookup \
        bin:/usr/bin/nl-qdisc-add \
        bin:/usr/bin/nl-qdisc-delete \
        bin:/usr/bin/nl-qdisc-list \
        bin:/usr/bin/nl-route-add \
        bin:/usr/bin/nl-route-delete \
        bin:/usr/bin/nl-route-get \
        bin:/usr/bin/nl-route-list \
        bin:/usr/bin/nl-rule-list \
        bin:/usr/bin/nl-tctree-list \
        bin:/usr/bin/nl-util-addr
    pkgsweep_package libnotify \
        bin:/usr/bin/notify-send
    pkgsweep_package libnumbertext \
        bin:/usr/bin/spellout
    pkgsweep_package libosinfo \
        bin:/usr/bin/osinfo-detect \
        bin:/usr/bin/osinfo-install-script \
        bin:/usr/bin/osinfo-query
    pkgsweep_package libotf \
        bin:/usr/bin/otfdump \
        bin:/usr/bin/otflist \
        bin:/usr/bin/otftobdf
    pkgsweep_package libpagemaker \
        bin:/usr/bin/pmd2raw \
        bin:/usr/bin/pmd2svg \
        bin:/usr/bin/pmd2text
    pkgsweep_package libpaper \
        bin:/usr/bin/paper \
        bin:/usr/bin/paperconf
    pkgsweep_package libqaccessibilityclient \
        bin:/usr/bin/dumper
    pkgsweep_package libqb-doxygen2man \
        bin:/usr/bin/doxygen2man
    pkgsweep_package libqmi \
        bin:/usr/bin/qmi-firmware-update \
        bin:/usr/bin/qmi-network \
        bin:/usr/bin/qmicli
    pkgsweep_package libqxp \
        bin:/usr/bin/qxp2raw \
        bin:/usr/bin/qxp2svg \
        bin:/usr/bin/qxp2text
    pkgsweep_package libraw \
        bin:/usr/bin/4channels \
        bin:/usr/bin/dcraw_emu \
        bin:/usr/bin/dcraw_half \
        bin:/usr/bin/half_mt \
        bin:/usr/bin/mem_image \
        bin:/usr/bin/multirender_test \
        bin:/usr/bin/postprocessing_benchmark \
        bin:/usr/bin/raw-identify \
        bin:/usr/bin/rawtextdump \
        bin:/usr/bin/simple_dcraw \
        bin:/usr/bin/unprocessed_raw
    pkgsweep_package librsvg \
        bin:/usr/bin/rsvg-convert
    pkgsweep_package libsepol-utils \
        bin:/usr/bin/chkcon \
        bin:/usr/bin/sepol_check_access \
        bin:/usr/bin/sepol_compute_av \
        bin:/usr/bin/sepol_compute_member \
        bin:/usr/bin/sepol_compute_relabel \
        bin:/usr/bin/sepol_validate_transition
    pkgsweep_package libstaroffice \
        bin:/usr/bin/sd2raw \
        bin:/usr/bin/sd2svg \
        bin:/usr/bin/sd2text \
        bin:/usr/bin/sdc2csv \
        bin:/usr/bin/sdw2html
    pkgsweep_package libstoragemgmt-plugins \
        bin:/usr/bin/arcconf_lsmplugin \
        bin:/usr/bin/hpsa_lsmplugin \
        bin:/usr/bin/local_lsmplugin \
        bin:/usr/bin/megaraid_lsmplugin \
        bin:/usr/bin/nfs_lsmplugin \
        bin:/usr/bin/targetd_lsmplugin
    pkgsweep_package libtar \
        bin:/usr/bin/libtar
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
