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
# @Desc      :   包级检查 qt6-qt3d: 共享库 soname libQt63DAnimation.so.6 libQt63DCore.so.6 libQt63DExtras.so.6 libQt63DInput.so.6 libQt63DLogic.so.6 libQt63DQuick.so.6 libQt63DQuickAnimation.so.6 libQt63DQuickExtras.so.6 libQt63DQuickInput.so.6 libQt63DQuickLogic.so.6 libQt63DQuickRender.so.6 libQt63DQuickScene2D.so.6 libQt63DQuickScene3D.so.6 libQt63DRender.so.6 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="qt6-qt3d"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libQt63DAnimation.so.6 libQt63DCore.so.6 libQt63DExtras.so.6 libQt63DInput.so.6 libQt63DLogic.so.6 libQt63DQuick.so.6 libQt63DQuickAnimation.so.6 libQt63DQuickExtras.so.6 libQt63DQuickInput.so.6 libQt63DQuickLogic.so.6 libQt63DQuickRender.so.6 libQt63DQuickScene2D.so.6 libQt63DQuickScene3D.so.6 libQt63DRender.so.6
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
