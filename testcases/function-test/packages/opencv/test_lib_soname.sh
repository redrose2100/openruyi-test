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
# @Desc      :   包级检查 opencv: 共享库 soname libopencv_calib.so.5 libopencv_calib.so.501 libopencv_core.so.5 libopencv_core.so.501 libopencv_dnn.so.5 libopencv_dnn.so.501 libopencv_features.so.5 libopencv_features.so.501 libopencv_flann.so.5 libopencv_flann.so.501 libopencv_geometry.so.5 libopencv_geometry.so.501 libopencv_highgui.so.5 libopencv_highgui.so.501 libopencv_imgcodecs.so.5 libopencv_imgcodecs.so.501 libopencv_imgproc.so.5 libopencv_imgproc.so.501 libopencv_objdetect.so.5 libopencv_objdetect.so.501 libopencv_photo.so.5 libopencv_photo.so.501 libopencv_ptcloud.so.5 libopencv_ptcloud.so.501 libopencv_stereo.so.5 libopencv_stereo.so.501 libopencv_stitching.so.5 libopencv_stitching.so.501 libopencv_video.so.5 libopencv_video.so.501 libopencv_videoio.so.5 libopencv_videoio.so.501 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="opencv"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libopencv_calib.so.5 libopencv_calib.so.501 libopencv_core.so.5 libopencv_core.so.501 libopencv_dnn.so.5 libopencv_dnn.so.501 libopencv_features.so.5 libopencv_features.so.501 libopencv_flann.so.5 libopencv_flann.so.501 libopencv_geometry.so.5 libopencv_geometry.so.501 libopencv_highgui.so.5 libopencv_highgui.so.501 libopencv_imgcodecs.so.5 libopencv_imgcodecs.so.501 libopencv_imgproc.so.5 libopencv_imgproc.so.501 libopencv_objdetect.so.5 libopencv_objdetect.so.501 libopencv_photo.so.5 libopencv_photo.so.501 libopencv_ptcloud.so.5 libopencv_ptcloud.so.501 libopencv_stereo.so.5 libopencv_stereo.so.501 libopencv_stitching.so.5 libopencv_stitching.so.501 libopencv_video.so.5 libopencv_video.so.501 libopencv_videoio.so.5 libopencv_videoio.so.501
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
