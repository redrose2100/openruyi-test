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
# @Desc      :   包级检查 libblockdev: 共享库 soname libbd_btrfs.so.3 libbd_crypto.so.3 libbd_dm.so.3 libbd_fs.so.3 libbd_loop.so.3 libbd_lvm-dbus.so.3 libbd_lvm.so.3 libbd_mdraid.so.3 libbd_mpath.so.3 libbd_nvdimm.so.3 libbd_nvme.so.3 libbd_part.so.3 libbd_smart.so.3 libbd_smartmontools.so.3 libbd_swap.so.3 libbd_utils.so.3 libblockdev.so.3 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="libblockdev"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libbd_btrfs.so.3 libbd_crypto.so.3 libbd_dm.so.3 libbd_fs.so.3 libbd_loop.so.3 libbd_lvm-dbus.so.3 libbd_lvm.so.3 libbd_mdraid.so.3 libbd_mpath.so.3 libbd_nvdimm.so.3 libbd_nvme.so.3 libbd_part.so.3 libbd_smart.so.3 libbd_smartmontools.so.3 libbd_swap.so.3 libbd_utils.so.3 libblockdev.so.3
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
