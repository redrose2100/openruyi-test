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
# @Desc      :   包级检查 freerdp: 共享库 soname libfreerdp-client3.so.3 libfreerdp-server-proxy3.so.3 libfreerdp-server3.so.3 libfreerdp-shadow-subsystem3.so.3 libfreerdp-shadow3.so.3 libfreerdp3.so.3 librdtk0.so.0 libuwac0.so.0 libwinpr-tools3.so.3 libwinpr3.so.3 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="freerdp"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libfreerdp-client3.so.3 libfreerdp-server-proxy3.so.3 libfreerdp-server3.so.3 libfreerdp-shadow-subsystem3.so.3 libfreerdp-shadow3.so.3 libfreerdp3.so.3 librdtk0.so.0 libuwac0.so.0 libwinpr-tools3.so.3 libwinpr3.so.3
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
