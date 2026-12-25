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
# @Desc      :   包级检查 tpm2-tss: 共享库 soname libtss2-esys.so.0 libtss2-fapi.so.1 libtss2-mu.so.0 libtss2-policy.so.0 libtss2-rc.so.0 libtss2-sys.so.1 libtss2-tcti-cmd.so.0 libtss2-tcti-device.so.0 libtss2-tcti-i2c-helper.so.0 libtss2-tcti-mssim.so.0 libtss2-tcti-null.so.0 libtss2-tcti-pcap.so.0 libtss2-tcti-spi-helper.so.0 libtss2-tcti-spi-ltt2go.so.0 libtss2-tcti-spidev.so.0 libtss2-tcti-swtpm.so.0 libtss2-tctildr.so.0 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="tpm2-tss"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libtss2-esys.so.0 libtss2-fapi.so.1 libtss2-mu.so.0 libtss2-policy.so.0 libtss2-rc.so.0 libtss2-sys.so.1 libtss2-tcti-cmd.so.0 libtss2-tcti-device.so.0 libtss2-tcti-i2c-helper.so.0 libtss2-tcti-mssim.so.0 libtss2-tcti-null.so.0 libtss2-tcti-pcap.so.0 libtss2-tcti-spi-helper.so.0 libtss2-tcti-spi-ltt2go.so.0 libtss2-tcti-spidev.so.0 libtss2-tcti-swtpm.so.0 libtss2-tctildr.so.0
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
