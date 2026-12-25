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
# @Desc      :   包级检查 kf6-kirigami: 共享库 soname libKirigami.so.6 libKirigamiControls.so.6 libKirigamiDelegates.so.6 libKirigamiDialogs.so.6 libKirigamiForms.so.6 libKirigamiFormsPrivateCards.so.6 libKirigamiFormsPrivateFlat.so.6 libKirigamiFormsPrivateTemplates.so.6 libKirigamiLayouts.so.6 libKirigamiLayoutsPrivate.so.6 libKirigamiPlatform.so.6 libKirigamiPrimitives.so.6 libKirigamiPrivate.so.6 libKirigamiTemplates.so.6 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="kf6-kirigami"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libKirigami.so.6 libKirigamiControls.so.6 libKirigamiDelegates.so.6 libKirigamiDialogs.so.6 libKirigamiForms.so.6 libKirigamiFormsPrivateCards.so.6 libKirigamiFormsPrivateFlat.so.6 libKirigamiFormsPrivateTemplates.so.6 libKirigamiLayouts.so.6 libKirigamiLayoutsPrivate.so.6 libKirigamiPlatform.so.6 libKirigamiPrimitives.so.6 libKirigamiPrivate.so.6 libKirigamiTemplates.so.6
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
